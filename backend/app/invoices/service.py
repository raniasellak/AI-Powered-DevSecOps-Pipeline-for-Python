"""
Services P3 :
  - génération de facture depuis une mission (hash = SHA-256 du PDF)
  - lien signé à usage limité
  - ancrage hash blockchain (sandbox)
  - journal d'audit append-only, chaîné par hash
"""
import hashlib
import hmac
import secrets
import uuid
from datetime import UTC, datetime, timedelta

from sqlalchemy.orm import Session

from ..config import settings
from ..missions.models import Mission
from .models import AuditLog, BlockchainProof, Invoice
from .pdf import generate_invoice_pdf
from .utils import (
    GENESIS_HASH,
    compute_audit_hash,
    hash_token,
    sha256_bytes,
    verify_chain,
)

# Durée de validité du lien de paiement
SIGNED_LINK_TTL_HOURS = 48
DEFAULT_TAX_RATE = 0.20


# ---------------------------------------------------------------------------
# Numérotation des factures
# ---------------------------------------------------------------------------

def _next_invoice_number(db: Session) -> str:
    year = datetime.now(UTC).year
    count = db.query(Invoice).filter(
        Invoice.number.like(f"INV-{year}-%")
    ).count()
    return f"INV-{year}-{count + 1:04d}"


# ---------------------------------------------------------------------------
# Hash de la facture = SHA-256 du PDF
# ---------------------------------------------------------------------------

def compute_invoice_hash(invoice: Invoice, mission: Mission) -> str:
    """
    SHA-256 du PDF de la facture. Le PDF est déterministe (voir pdf.py) :
    les mêmes données en base redonnent exactement les mêmes octets, donc
    le même hash. C'est ce hash qui est ancré (preuve blockchain).
    """
    return sha256_bytes(generate_invoice_pdf(invoice, mission))


def verify_invoice_integrity(invoice: Invoice, db: Session) -> dict:
    """
    Régénère le PDF depuis la base et compare son hash :
      - au hash enregistré à la création de la facture ;
      - au hash ancré dans la preuve blockchain.
    Une facture modifiée en base (ex. montant gonflé) ne correspond plus.
    """
    mission = db.query(Mission).filter(Mission.id == invoice.mission_id).first()
    recomputed = compute_invoice_hash(invoice, mission)
    proof = db.query(BlockchainProof).filter(BlockchainProof.invoice_id == invoice.id).first()
    matches_stored = hmac.compare_digest(recomputed, invoice.content_hash or "")
    matches_proof = proof is not None and hmac.compare_digest(recomputed, proof.content_hash)
    return {
        "invoice_id": invoice.id,
        "recomputed_hash": recomputed,
        "stored_hash": invoice.content_hash,
        "anchored_hash": proof.content_hash if proof else None,
        "valid": matches_stored and matches_proof,
    }


# ---------------------------------------------------------------------------
# Génération de facture
# ---------------------------------------------------------------------------

def create_invoice_for_mission(mission_id: uuid.UUID, db: Session) -> Invoice:
    """
    Génère une facture depuis une mission confirmée.
    - Le montant est copié depuis la mission et ne peut pas être modifié.
    - Une seule facture par mission (contrainte unique en base).
    """
    mission = db.query(Mission).filter(Mission.id == mission_id).first()
    if not mission:
        raise ValueError("Mission introuvable")
    if mission.status != "confirmed":
        raise ValueError("La mission doit être confirmée avant de facturer")

    existing = db.query(Invoice).filter(Invoice.mission_id == mission_id).first()
    if existing:
        raise ValueError("Une facture existe déjà pour cette mission")

    # id, date et TVA fixés ici (et non par les valeurs par défaut de la base)
    # car ils apparaissent dans le PDF dont on calcule le hash juste après
    invoice = Invoice(
        id=uuid.uuid4(),
        mission_id=mission.id,
        number=_next_invoice_number(db),
        amount=mission.amount,   # montant figé
        tax_rate=DEFAULT_TAX_RATE,
        created_at=datetime.now(UTC),
    )
    invoice.content_hash = compute_invoice_hash(invoice, mission)
    db.add(invoice)

    mission.status = "invoiced"
    db.commit()
    db.refresh(invoice)
    return invoice


# ---------------------------------------------------------------------------
# Lien signé à usage limité
# ---------------------------------------------------------------------------

# Format du token (tous les caractères sont sûrs dans une URL) :
#     <invoice_id hex>.<expiration unix>.<nonce aléatoire>.<signature HMAC-SHA256>
# - la signature couvre l'identifiant de facture, l'expiration et le nonce :
#   impossible de forger un lien ou de prolonger sa durée sans la clé serveur ;
# - la base ne stocke que le SHA-256 du token (comme un mot de passe) : une fuite
#   de la base ne donne pas de lien de paiement utilisable ;
# - générer un nouveau lien remplace le hash stocké, donc invalide l'ancien.

# Libellé de domaine de la signature HMAC, pas un mot de passe (faux positif Bandit B105)
_TOKEN_PURPOSE = "invoice-pay-link"  # nosec B105


def _token_signature(invoice_hex: str, expires_ts: int, nonce: str) -> str:
    message = f"{_TOKEN_PURPOSE}|{invoice_hex}|{expires_ts}|{nonce}"
    return hmac.new(
        settings.jwt_secret_key.encode(),
        message.encode(),
        hashlib.sha256,
    ).hexdigest()


def _build_pay_token(invoice_id: uuid.UUID, expires_at: datetime) -> str:
    """Construit un token signé pour une facture et une date d'expiration."""
    invoice_hex = invoice_id.hex
    expires_ts = int(expires_at.timestamp())
    nonce = secrets.token_urlsafe(16)
    return f"{invoice_hex}.{expires_ts}.{nonce}.{_token_signature(invoice_hex, expires_ts, nonce)}"


def _parse_pay_token(token: str) -> tuple[uuid.UUID, int]:
    """
    Vérifie la forme et la signature du token.
    Retourne (invoice_id, expiration unix) ; lève ValueError("Lien invalide") sinon.
    """
    parts = token.split(".")
    if len(parts) != 4:
        raise ValueError("Lien invalide")
    invoice_hex, expires_raw, nonce, signature = parts
    try:
        invoice_id = uuid.UUID(hex=invoice_hex)
        expires_ts = int(expires_raw)
    except ValueError:
        raise ValueError("Lien invalide") from None
    expected = _token_signature(invoice_hex, expires_ts, nonce)
    # comparaison en temps constant : pas de fuite de la signature par le timing
    if not hmac.compare_digest(expected, signature):
        raise ValueError("Lien invalide")
    return invoice_id, expires_ts


def generate_pay_link(invoice_id: uuid.UUID, base_url: str, db: Session) -> dict:
    """
    Crée un token signé à usage unique valable SIGNED_LINK_TTL_HOURS heures.
    Retourne l'URL de paiement et la date d'expiration.
    Le token en clair n'est renvoyé qu'ici : seul son hash est stocké.
    """
    invoice = db.query(Invoice).filter(Invoice.id == invoice_id).first()
    if not invoice:
        raise ValueError("Facture introuvable")
    if invoice.token_used:
        raise ValueError("Le lien de paiement a déjà été utilisé")

    expires_at = datetime.now(UTC) + timedelta(hours=SIGNED_LINK_TTL_HOURS)
    token = _build_pay_token(invoice.id, expires_at)

    invoice.signed_token = hash_token(token)
    invoice.token_expires_at = expires_at
    db.commit()

    return {
        "pay_url": f"{base_url}/pay/{token}",
        "expires_at": expires_at,
    }


def consume_pay_link(token: str, db: Session) -> Invoice:
    """
    Valide et consomme un lien de paiement.
    - Refuse un token mal formé ou dont la signature HMAC est fausse.
    - Refuse un token qui n'est pas le dernier lien émis pour la facture.
    - Refuse un lien déjà utilisé ou expiré.
    """
    invoice_id, expires_ts = _parse_pay_token(token)

    invoice = db.query(Invoice).filter(
        Invoice.id == invoice_id,
        Invoice.signed_token == hash_token(token),
    ).first()
    if not invoice:
        raise ValueError("Lien invalide")
    if invoice.token_used:
        raise ValueError("Lien déjà utilisé")

    now = datetime.now(UTC)
    stored_expiry = invoice.token_expires_at
    if stored_expiry.tzinfo is None:  # SQLite relit les dates sans fuseau
        stored_expiry = stored_expiry.replace(tzinfo=UTC)
    if now.timestamp() >= expires_ts or now >= stored_expiry:
        raise ValueError("Lien expiré")

    invoice.token_used = True
    db.commit()
    db.refresh(invoice)
    return invoice


# ---------------------------------------------------------------------------
# Ancrage blockchain (sandbox)
# ---------------------------------------------------------------------------

def anchor_to_blockchain(invoice: Invoice, db: Session) -> BlockchainProof:
    """
    Ancre le hash de la facture sur la blockchain (simulé en sandbox).
    En production, remplacer par un appel à un nœud Ethereum/IPFS.
    """
    existing = db.query(BlockchainProof).filter(
        BlockchainProof.invoice_id == invoice.id
    ).first()
    if existing:
        return existing

    # Sandbox : tx_hash = SHA-256(content_hash + timestamp)
    raw = f"{invoice.content_hash}|{datetime.now(UTC).isoformat()}"
    tx_hash = hashlib.sha256(raw.encode()).hexdigest()

    proof = BlockchainProof(
        invoice_id=invoice.id,
        content_hash=invoice.content_hash,
        tx_hash=tx_hash,
    )
    db.add(proof)
    db.commit()
    db.refresh(proof)
    return proof


# ---------------------------------------------------------------------------
# Journal d'audit append-only
# ---------------------------------------------------------------------------

def append_audit_entry(
    actor_id: uuid.UUID,
    action: str,
    resource: str,
    resource_id: str,
    db: Session,
    detail: str | None = None,
) -> AuditLog:
    """
    Ajoute une ligne chaînée au journal, sans commit (l'appelant commite,
    pour que l'action et sa trace soient enregistrées dans la même transaction).
    """
    last = db.query(AuditLog).order_by(AuditLog.seq.desc()).first()
    entry = AuditLog(
        id=uuid.uuid4(),
        seq=(last.seq + 1) if last else 1,
        actor_id=actor_id,
        action=action,
        resource=resource,
        resource_id=resource_id,
        detail=detail,
        created_at=datetime.now(UTC),
        prev_hash=last.entry_hash if last else GENESIS_HASH,
    )
    entry.entry_hash = compute_audit_hash(entry.prev_hash, action, entry.hash_payload())
    db.add(entry)
    db.flush()  # la session n'a pas d'autoflush : rend la ligne visible pour la suivante
    return entry


def log_action(
    actor_id: uuid.UUID,
    action: str,
    resource: str,
    resource_id: str,
    db: Session,
    detail: str | None = None,
) -> None:
    """Ajoute une entrée au journal d'audit — jamais de mise à jour ni suppression."""
    append_audit_entry(actor_id, action, resource, resource_id, db, detail)
    db.commit()


def verify_audit_chain(db: Session) -> dict:
    """
    Recalcule toute la chaîne du journal (utils.verify_chain).
    valid=False si une ligne a été modifiée, supprimée ou insérée hors application.
    """
    rows = db.query(AuditLog).order_by(AuditLog.seq).all()
    entries = [
        {
            "prev_hash": row.prev_hash,
            "event": row.action,
            "payload": row.hash_payload(),
            "hash": row.entry_hash,
        }
        for row in rows
    ]
    # une ligne supprimée laisse un trou dans les numéros de séquence
    no_gap = [row.seq for row in rows] == list(range(1, len(rows) + 1))
    return {"entries": len(rows), "valid": no_gap and verify_chain(entries)}


# ---------------------------------------------------------------------------
# Paiement confirmé (appelé par le webhook de P4 — cf. docs/contrat.md)
# ---------------------------------------------------------------------------

class PaymentNotApprovedError(PermissionError):
    """
    Paiement refusé : aucun membre « finance » n'a approuvé la mission (M12).
    Toute route qui appelle mark_invoice_paid (webhook de P4) répond 403 :
    voir le gestionnaire d'exception dans app/main.py.
    """


def mark_invoice_paid(invoice_id: uuid.UUID, db: Session) -> Invoice:
    """
    Marque la facture comme payée après un webhook de paiement validé (P4).

    - Seul point d'entrée qui fait passer une mission à « paid » : c'est ce
      statut qui alimente l'historique du freelance (pas d'entrée inventée).
    - Idempotent : un webhook rejoué ou un double clic ne crée ni second
      passage à « paid », ni seconde ligne d'audit, ni seconde preuve.
    - Refuse si la mission n'est pas au statut « invoiced ».
    - Refuse si aucun membre « finance » n'a approuvé le paiement
      (payment_approved_by_id vide) : sinon le webhook contournerait la
      séparation des rôles recruteur / finance (menace M12, risque R10).
    - Ancre le hash de la facture (preuve blockchain) et journalise l'action.
    """
    invoice = db.query(Invoice).filter(Invoice.id == invoice_id).first()
    if not invoice:
        raise ValueError("Facture introuvable")

    # Verrou de ligne (effectif sur PostgreSQL) contre deux webhooks simultanés
    mission = (
        db.query(Mission)
        .filter(Mission.id == invoice.mission_id)
        .with_for_update()
        .first()
    )
    if not mission:
        raise ValueError("Mission introuvable")

    if mission.status == "paid":
        return invoice  # déjà traité : rejeu ignoré
    if mission.status != "invoiced":
        raise ValueError("La mission doit être facturée avant d'être payée")
    if mission.payment_approved_by_id is None:
        raise PaymentNotApprovedError("Paiement non approuvé par la finance")

    mission.status = "paid"
    mission.paid_at = datetime.now(UTC)
    append_audit_entry(
        mission.client_id,  # le payeur ; le webhook n'a pas d'utilisateur connecté
        "invoice.paid",
        "invoice",
        str(invoice.id),
        db,
        detail="source=payment_webhook",
    )
    # anchor_to_blockchain commite la mise à jour, l'audit et la preuve ensemble
    anchor_to_blockchain(invoice, db)
    db.refresh(invoice)
    return invoice
