import uuid

from fastapi import APIRouter, Depends, HTTPException, Request, status
from fastapi.responses import Response
from sqlalchemy import or_, select
from sqlalchemy.orm import Session

from ..auth.deps import get_current_user
from ..auth.models import OrganisationMember, User
from ..database import get_db
from ..missions.models import Mission
from ..missions.router import Page  # limit / offset bornés (M11, R15), comme P2
from ..organisations.deps import get_membership
from .models import AuditLog, BlockchainProof, Invoice
from .pdf import generate_invoice_pdf
from .schemas import (
    AuditChainStatus,
    AuditLogRead,
    BlockchainProofRead,
    HistoryEntry,
    InvoiceIntegrity,
    InvoicePayLink,
    InvoiceRead,
    InvoiceSummaryRead,
)
from .service import (
    anchor_to_blockchain,
    consume_pay_link,
    create_invoice_for_mission,
    generate_pay_link,
    log_action,
    verify_audit_chain,
    verify_invoice_integrity,
)
from .utils import sha256_bytes

router = APIRouter(prefix="/v1", tags=["invoices"])


# ---------------------------------------------------------------------------
# Contrôle d'accès
# ---------------------------------------------------------------------------
# Les missions (création, livraison, confirmation) sont gérées par le module
# de P2 (app/missions/router.py). Ce routeur ne fait que la facturation.


# Règle commune avec missions et organisations (R09, IDOR) :
# - pas partie de la mission -> 404, même réponse qu'un identifiant inexistant,
#   pour ne pas révéler qu'une facture d'une autre organisation existe ;
# - partie de la mission mais sans le bon rôle (ex. le client qui demande le
#   lien de paiement du freelance) -> 403.


def _forbidden() -> HTTPException:
    return HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Accès interdit")


def _invoice_not_found() -> HTTPException:
    return HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Facture introuvable")


def _mission_not_found() -> HTTPException:
    return HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Mission introuvable")


def _load_invoice_and_mission(invoice_id: uuid.UUID, db: Session) -> tuple[Invoice, Mission]:
    invoice = db.get(Invoice, invoice_id)
    if invoice is None:
        raise _invoice_not_found()
    mission = db.get(Mission, invoice.mission_id)
    if mission is None:
        raise _invoice_not_found()
    return invoice, mission


def _is_freelance_or_admin(mission: Mission, user: User) -> bool:
    return user.role == "admin" or mission.freelance_id == user.id


def _is_party(mission: Mission, user: User, db: Session) -> bool:
    """Freelance, client, membre de l'entreprise de la mission, ou admin."""
    if _is_freelance_or_admin(mission, user) or mission.client_id == user.id:
        return True
    return mission.organization_id is not None and (
        get_membership(db, user.id, mission.organization_id) is not None
    )


# ---------------------------------------------------------------------------
# Factures
# ---------------------------------------------------------------------------

def _to_summary(invoice: Invoice, mission: Mission, proof: BlockchainProof | None) -> InvoiceSummaryRead:
    return InvoiceSummaryRead(
        id=invoice.id,
        mission_id=invoice.mission_id,
        number=invoice.number,
        amount=float(invoice.amount),
        tax_rate=float(invoice.tax_rate),
        content_hash=invoice.content_hash,
        token_used=invoice.token_used,
        created_at=invoice.created_at,
        mission_title=mission.title,
        mission_status=mission.status,
        currency="MAD",
        paid_at=mission.paid_at,
        has_proof=proof is not None,
        tx_hash=proof.tx_hash if proof else None,
    )


@router.get("/invoices", response_model=list[InvoiceSummaryRead])
def list_invoices(
    page: Page = Depends(),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """
    Liste toutes les factures visibles par l'utilisateur connecté :
    - admin : toutes les factures ;
    - freelance : factures de ses missions ;
    - entreprise : factures des missions de ses organisations (ou en tant que client).
    """
    stmt = (
        select(Invoice, Mission)
        .join(Mission, Invoice.mission_id == Mission.id)
        .order_by(Invoice.created_at.desc(), Invoice.id)
    )
    if current_user.role != "admin":
        org_ids = select(OrganisationMember.organisation_id).where(
            OrganisationMember.user_id == current_user.id
        )
        stmt = stmt.where(
            or_(
                Mission.freelance_id == current_user.id,
                Mission.client_id == current_user.id,
                Mission.organization_id.in_(org_ids),
            )
        )
    rows = db.execute(page.apply(stmt)).all()
    if not rows:
        return []
    inv_ids = [inv.id for inv, _ in rows]
    proofs = {
        p.invoice_id: p
        for p in db.scalars(
            select(BlockchainProof).where(BlockchainProof.invoice_id.in_(inv_ids))
        ).all()
    }
    return [_to_summary(inv, mission, proofs.get(inv.id)) for inv, mission in rows]


@router.get("/invoices/{invoice_id}", response_model=InvoiceSummaryRead)
def get_invoice(
    invoice_id: uuid.UUID,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """Retourne le détail d'une facture (réservé aux parties de la mission)."""
    invoice, mission = _load_invoice_and_mission(invoice_id, db)
    if not _is_party(mission, current_user, db):
        raise _invoice_not_found()
    proof = db.query(BlockchainProof).filter(
        BlockchainProof.invoice_id == invoice.id
    ).first()
    return _to_summary(invoice, mission, proof)


@router.post("/missions/{mission_id}/invoice", response_model=InvoiceRead, status_code=201)
def generate_invoice(
    mission_id: uuid.UUID,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """
    Génère la facture d'une mission confirmée.
    Réservé au freelance de la mission (ou à un admin) : un autre utilisateur
    connecté ne peut pas facturer la mission de quelqu'un d'autre.
    Le montant est verrouillé sur celui de la mission.
    Ancre automatiquement le hash sur la blockchain.
    """
    mission = db.get(Mission, mission_id)
    if mission is None or not _is_party(mission, current_user, db):
        raise _mission_not_found()
    if not _is_freelance_or_admin(mission, current_user):
        raise _forbidden()
    try:
        invoice = create_invoice_for_mission(mission_id, db)
    except ValueError as e:
        raise HTTPException(status_code=400, detail=str(e))

    anchor_to_blockchain(invoice, db)
    log_action(current_user.id, "invoice.created", "invoice", str(invoice.id), db,
               detail=f"number={invoice.number} amount={invoice.amount}")
    return invoice


@router.post("/invoices/{invoice_id}/pay-link", response_model=InvoicePayLink)
def get_pay_link(
    invoice_id: uuid.UUID,
    request: Request,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """
    Génère un lien de paiement signé à usage unique (valable 48h).
    Réservé au freelance de la mission (ou à un admin) : sinon n'importe quel
    utilisateur connecté pourrait obtenir le lien de paiement d'une autre facture.
    """
    _, mission = _load_invoice_and_mission(invoice_id, db)
    if not _is_party(mission, current_user, db):
        raise _invoice_not_found()
    if not _is_freelance_or_admin(mission, current_user):
        raise _forbidden()

    # le lien désigne la route POST /v1/pay/{token} de ce routeur
    base_url = str(request.base_url).rstrip("/") + router.prefix
    try:
        result = generate_pay_link(invoice_id, base_url, db)
    except ValueError as e:
        raise HTTPException(status_code=400, detail=str(e))

    log_action(current_user.id, "invoice.pay_link_generated", "invoice", str(invoice_id), db)
    return result


@router.post("/pay/{token}", response_model=InvoiceRead)
def use_pay_link(token: str, db: Session = Depends(get_db)):
    """
    Consomme un lien de paiement signé (à usage unique).
    - POST et non GET : un GET doit rester sans effet. Sinon un aperçu de lien
      (messagerie, antivirus, robot) qui ouvre l'URL consommerait le lien
      avant le payeur.
    - Refuse si expiré ou déjà utilisé.
    """
    try:
        invoice = consume_pay_link(token, db)
    except ValueError as e:
        raise HTTPException(status_code=400, detail=str(e))
    return invoice


@router.get("/invoices/{invoice_id}/proof", response_model=BlockchainProofRead)
def get_blockchain_proof(
    invoice_id: uuid.UUID,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """
    Retourne la preuve blockchain d'une facture.
    Réservé aux parties de la mission (freelance, client, membres de
    l'entreprise) et aux admins : pas de lecture des factures des autres (IDOR).
    """
    _, mission = _load_invoice_and_mission(invoice_id, db)
    if not _is_party(mission, current_user, db):
        raise _invoice_not_found()
    proof = db.query(BlockchainProof).filter(
        BlockchainProof.invoice_id == invoice_id
    ).first()
    if not proof:
        raise HTTPException(status_code=404, detail="Preuve introuvable")
    return proof


@router.get("/invoices/{invoice_id}/pdf")
def download_invoice_pdf(
    invoice_id: uuid.UUID,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """Télécharge la facture en PDF."""
    invoice, mission = _load_invoice_and_mission(invoice_id, db)
    # Les parties de la mission (freelance, client, membres org) ou admin peuvent télécharger
    if not _is_party(mission, current_user, db):
        raise _invoice_not_found()

    pdf_bytes = generate_invoice_pdf(invoice, mission)
    return Response(
        content=pdf_bytes,
        media_type="application/pdf",
        headers={
            "Content-Disposition": f"attachment; filename={invoice.number}.pdf",
            # permet de comparer le fichier reçu avec la preuve ancrée
            "X-Invoice-SHA256": sha256_bytes(pdf_bytes),
        },
    )


@router.get("/invoices/{invoice_id}/verify", response_model=InvoiceIntegrity)
def verify_invoice(
    invoice_id: uuid.UUID,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """
    Vérifie l'intégrité d'une facture : le PDF régénéré depuis la base doit
    avoir le même SHA-256 que celui enregistré et ancré à sa création.
    """
    invoice, mission = _load_invoice_and_mission(invoice_id, db)
    if not _is_party(mission, current_user, db):
        raise _invoice_not_found()
    return verify_invoice_integrity(invoice, db)


# ---------------------------------------------------------------------------
# Historique du freelance
# ---------------------------------------------------------------------------

@router.get("/me/history", response_model=list[HistoryEntry])
def get_my_history(
    page: Page = Depends(),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """
    Retourne l'historique des missions payées du freelance connecté.
    Règle d'intégrité : seules les missions avec statut 'paid' apparaissent.
    Paginé : limit (1 à 100, 50 par défaut) et offset, jamais toute la table.
    """
    missions = db.query(Mission).filter(
        Mission.freelance_id == current_user.id,
        Mission.status == "paid",
    ).order_by(Mission.paid_at.desc(), Mission.id).limit(page.limit).offset(page.offset).all()

    history = []
    for mission in missions:
        invoice = db.query(Invoice).filter(Invoice.mission_id == mission.id).first()
        proof = None
        if invoice:
            proof = db.query(BlockchainProof).filter(
                BlockchainProof.invoice_id == invoice.id
            ).first()
        history.append(HistoryEntry(
            mission=mission,
            invoice=invoice,
            blockchain_proof=proof,
        ))
    return history


@router.get("/me/invoices", response_model=list[HistoryEntry])
def get_my_invoices(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """
    Retourne toutes les factures du freelance connecté, payées ou en attente
    (statut porté par mission.status), de la plus récente à la plus ancienne.
    Filtré sur l'utilisateur du jeton : aucun identifiant à fournir (pas d'IDOR).
    """
    rows = (
        db.query(Mission, Invoice, BlockchainProof)
        .join(Invoice, Invoice.mission_id == Mission.id)
        .outerjoin(BlockchainProof, BlockchainProof.invoice_id == Invoice.id)
        .filter(Mission.freelance_id == current_user.id)
        .order_by(Invoice.created_at.desc(), Invoice.number.desc())
        .all()
    )
    return [
        HistoryEntry(mission=mission, invoice=invoice, blockchain_proof=proof)
        for mission, invoice, proof in rows
    ]


# ---------------------------------------------------------------------------
# Journal d'audit (admin uniquement)
# ---------------------------------------------------------------------------

@router.get("/audit-logs", response_model=list[AuditLogRead])
def get_audit_logs(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """Retourne le journal d'audit — réservé aux admins."""
    if current_user.role != "admin":
        raise HTTPException(status_code=403, detail="Réservé aux admins")
    logs = db.query(AuditLog).order_by(AuditLog.seq.desc()).limit(500).all()
    return logs


@router.get("/audit-logs/verify", response_model=AuditChainStatus)
def verify_audit_logs(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """Recalcule la chaîne de hash du journal — réservé aux admins."""
    if current_user.role != "admin":
        raise HTTPException(status_code=403, detail="Réservé aux admins")
    return verify_audit_chain(db)
