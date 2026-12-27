"""Routes du module P4 : paiement d'une mission via PayPal sandbox.

Regles de securite :
- seul un membre finance de l'entreprise paie, et jamais celui qui a
  recrute ou confirme (separation des roles) ;
- on ne paie qu'une mission facturee (module P3), au montant de la facture :
  le client n'envoie aucun montant ;
- un seul paiement ouvert par mission : un double clic renvoie le meme ;
- au-dessus du seuil, un 2e membre finance, different du 1er, doit approuver ;
- la mission ne devient "paid" qu'au webhook PayPal signe, verifie aupres
  de PayPal, recent, jamais traite deux fois, et au bon montant ; c'est alors
  mark_invoice_paid (P3) qui la passe a "paid" (audit + preuve blockchain).
"""

import json
import logging
import uuid
from datetime import UTC, datetime, timedelta
from decimal import ROUND_HALF_UP, Decimal

from fastapi import (
    APIRouter,
    BackgroundTasks,
    Depends,
    HTTPException,
    Request,
    Response,
    status,
)
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from ..auth.deps import get_current_user
from ..auth.models import User
from ..config import settings
from ..database import get_db
from ..invoices import service as invoice_service
from ..invoices.models import Invoice
from ..missions import models as mission_models
from ..organisations.deps import FINANCE, not_found, require_org_role
from . import fraud, models, paypal_client, receipt, schemas

router = APIRouter(tags=["payments"])
logger = logging.getLogger(__name__)


def _conflict(detail: str) -> HTTPException:
    return HTTPException(status.HTTP_409_CONFLICT, detail)


def _load_for_finance(
    db: Session, mission_id: uuid.UUID, user: User
) -> mission_models.Mission:
    """Mission de l'entreprise, vue par un membre finance qui n'a ni recrute
    ni confirme (separation des roles)."""
    mission = db.get(mission_models.Mission, mission_id)
    if mission is None or mission.organization_id is None:
        raise not_found()
    # Non-membre -> 404, membre sans role finance -> 403
    require_org_role(db, user.id, mission.organization_id, (FINANCE,))
    if user.id in (mission.client_id, mission.confirmed_by_id):
        raise HTTPException(status.HTTP_403_FORBIDDEN, "Acces refuse.")
    return mission


def _needs_second_approval(mission: mission_models.Mission) -> bool:
    return mission.amount >= settings.payment_double_validation_threshold


def _second_approval(
    db: Session, mission_id: uuid.UUID
) -> models.SecondApproval | None:
    return db.scalar(
        select(models.SecondApproval).where(
            models.SecondApproval.mission_id == mission_id
        )
    )


def _invoice_for(db: Session, mission_id: uuid.UUID) -> Invoice | None:
    return db.scalar(select(Invoice).where(Invoice.mission_id == mission_id))


# Etats PayPal d'une commande deja validee par le payeur : ne jamais en recreer
ORDER_APPROVED = "APPROVED"
ORDER_COMPLETED = "COMPLETED"


def _aware(dt: datetime) -> datetime:
    # SQLite relit les dates sans fuseau
    return dt if dt.tzinfo else dt.replace(tzinfo=UTC)


# Une commande se cree en quelques secondes (delai PayPal : 10 s par appel)
PAYMENT_CREATION_GRACE = timedelta(minutes=2)
ACTIVE, CREATING, STALE = "active", "creating", "stale"


def _pending_state(payment: models.Payment) -> str:
    """Etat d'un paiement en attente :
    - CREATING : pas encore de lien, commande PayPal en cours de creation ;
    - STALE : sans lien depuis trop longtemps, ou plus vieux que la duree de
      vie d'une commande PayPal non validee ;
    - ACTIVE : lien encore valable (double clic -> meme paiement).
    """
    age = datetime.now(UTC) - _aware(payment.created_at)
    if payment.approve_url is None or payment.paypal_order_id is None:
        return CREATING if age < PAYMENT_CREATION_GRACE else STALE
    if age > timedelta(minutes=settings.payment_pending_ttl_minutes):
        return STALE
    return ACTIVE


def _other_captured(db: Session, payment: models.Payment) -> bool:
    """Un autre paiement de la meme mission est-il deja encaisse ?"""
    return (
        db.scalar(
            select(models.Payment.id).where(
                models.Payment.mission_id == payment.mission_id,
                models.Payment.id != payment.id,
                models.Payment.status == models.PAYMENT_CAPTURED,
            )
        )
        is not None
    )


def _release_stale(db: Session, payment: models.Payment) -> None:
    """Libere un paiement abandonne, apres avoir verifie aupres de PayPal que
    le payeur ne l'a pas valide (sinon il pourrait payer deux fois).

    - commande validee : on demande l'encaissement, puis 409 ;
    - commande deja encaissee : 409, le webhook va confirmer ;
    - commande inconnue ou expiree : le paiement passe a « failed ».
    """
    # Verrou sur la ligne (le webhook prend le meme) puis statut relu : si le
    # payeur a valide pendant ce temps, le webhook a la main et on ne touche a rien
    payment = db.scalar(
        select(models.Payment)
        .where(models.Payment.id == payment.id)
        .with_for_update()
        .execution_options(populate_existing=True)
    )
    if payment.status == models.PAYMENT_CAPTURED:
        raise _conflict("Mission deja payee.")
    if payment.status != models.PAYMENT_PENDING:
        return  # deja remplace par une autre requete
    if payment.paypal_order_id is not None:
        try:
            order_status = paypal_client.get_order_status(
                order_id=payment.paypal_order_id
            )
            if order_status == ORDER_APPROVED:
                paypal_client.capture_order(
                    order_id=payment.paypal_order_id,
                    request_id=f"{payment.idempotency_key}-capture",
                )
        except paypal_client.PayPalError:
            raise HTTPException(
                status.HTTP_502_BAD_GATEWAY, "Service de paiement indisponible."
            ) from None
        if order_status in (ORDER_APPROVED, ORDER_COMPLETED):
            raise _conflict("Paiement deja valide chez PayPal : encaissement en cours.")
    logger.info("Paiement %s abandonne : nouvelle commande PayPal", payment.id)
    payment.status = models.PAYMENT_FAILED
    db.commit()


CENT = Decimal("0.01")


def amount_to_charge(invoice: Invoice) -> Decimal:
    """Montant envoye a PayPal : le TTC de la facture (comme sur le PDF),
    converti de la devise des factures vers celle du paiement au taux fixe."""
    ttc = (Decimal(invoice.amount) * (1 + Decimal(invoice.tax_rate))).quantize(
        CENT, rounding=ROUND_HALF_UP
    )
    if settings.invoice_currency == settings.payment_currency:
        return ttc
    return (ttc * settings.payment_exchange_rate).quantize(CENT, rounding=ROUND_HALF_UP)


def _open_payment(db: Session, mission_id: uuid.UUID) -> models.Payment | None:
    return db.scalar(
        select(models.Payment).where(
            models.Payment.mission_id == mission_id,
            models.Payment.status.in_(
                (models.PAYMENT_PENDING, models.PAYMENT_CAPTURED)
            ),
        )
    )


@router.post(
    "/missions/{mission_id}/second-approval",
    response_model=schemas.SecondApprovalRead,
    status_code=status.HTTP_201_CREATED,
)
def second_approval(
    mission_id: uuid.UUID,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    """Deuxieme accord finance, exige a partir du seuil (principe des 4 yeux)."""
    mission = _load_for_finance(db, mission_id, user)
    if mission.payment_approved_by_id is None:
        raise _conflict("Le premier accord finance manque.")
    if user.id == mission.payment_approved_by_id:
        # Les deux accords doivent venir de deux personnes differentes
        raise HTTPException(status.HTTP_403_FORBIDDEN, "Acces refuse.")
    if not _needs_second_approval(mission):
        raise _conflict("Montant sous le seuil : deuxieme accord inutile.")
    if mission.status == mission_models.MISSION_PAID:
        raise _conflict("Mission deja payee.")

    approval = models.SecondApproval(mission_id=mission.id, approved_by_id=user.id)
    db.add(approval)
    try:
        db.commit()
    except IntegrityError:
        # Contrainte unique : un seul deuxieme accord par mission
        db.rollback()
        raise _conflict("Deuxieme accord deja donne.")
    db.refresh(approval)
    return approval


@router.post(
    "/missions/{mission_id}/pay",
    response_model=schemas.PaymentRead,
    status_code=status.HTTP_201_CREATED,
)
def pay_mission(
    mission_id: uuid.UUID,
    response: Response,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    """Cree la commande PayPal et renvoie le lien ou le payeur la valide."""
    mission = _load_for_finance(db, mission_id, user)

    existing = _open_payment(db, mission.id)
    if mission.status == mission_models.MISSION_PAID or (
        existing is not None and existing.status == models.PAYMENT_CAPTURED
    ):
        raise _conflict("Mission deja payee.")
    state = _pending_state(existing) if existing is not None else None
    if state == ACTIVE:
        # Double clic ou nouvel essai : meme paiement, aucun second debit
        response.status_code = status.HTTP_200_OK
        return existing
    if state == CREATING:
        # Double clic pendant la creation : surtout pas de deuxieme commande
        raise _conflict(
            "Paiement en cours de creation, reessayez dans quelques secondes."
        )
    if state == STALE:
        # Paiement abandonne (PayPal ferme sans valider) : on en recree un
        _release_stale(db, existing)
    invoice = _invoice_for(db, mission.id)
    if mission.status != mission_models.MISSION_INVOICED or invoice is None:
        raise _conflict("La mission doit etre facturee avant paiement.")
    if mission.payment_approved_by_id is None:
        raise _conflict("Le paiement doit d'abord etre approuve par la finance.")
    if _needs_second_approval(mission) and _second_approval(db, mission.id) is None:
        raise _conflict("Montant eleve : un deuxieme accord finance est requis.")

    payment = models.Payment(
        mission_id=mission.id,
        # TTC de la facture (P3), converti en devise PayPal, puis fige
        amount=amount_to_charge(invoice),
        currency=settings.payment_currency,
        idempotency_key=uuid.uuid4().hex,
        created_by_id=user.id,
    )
    # Alerte seulement : le paiement continue quel que soit le score
    fraud.apply_score(db, mission, payment)
    db.add(payment)
    try:
        db.commit()
    except IntegrityError:
        # Requete simultanee : l'index unique a garde le premier paiement
        db.rollback()
        existing = _open_payment(db, mission.id)
        if existing is None:
            raise
        response.status_code = status.HTTP_200_OK
        return existing

    try:
        order = paypal_client.create_order(
            amount=payment.amount,
            currency=payment.currency,
            reference=str(mission.id),
            request_id=payment.idempotency_key,
        )
    except paypal_client.PayPalError:
        payment.status = models.PAYMENT_FAILED
        db.commit()
        raise HTTPException(
            status.HTTP_502_BAD_GATEWAY, "Service de paiement indisponible."
        )

    db.refresh(payment)
    payment.paypal_order_id = order.id
    payment.approve_url = order.approve_url
    db.commit()
    if payment.status != models.PAYMENT_PENDING:
        # Remplace pendant la creation de la commande : son lien n'est plus suivi
        logger.warning("Paiement %s remplace pendant sa creation", payment.id)
        raise _conflict("Paiement remplace entre-temps, reessayez.")
    db.refresh(payment)
    return payment


# ---------------------------------------------------------------------------
# Webhook PayPal : seule source de verite pour "paye"
# ---------------------------------------------------------------------------

MAX_WEBHOOK_BYTES = 64 * 1024
# Un message signe plus vieux que cela est refuse (rejeu d'un vieux message)
MAX_WEBHOOK_AGE = timedelta(minutes=15)
EVENT_APPROVED = "CHECKOUT.ORDER.APPROVED"
EVENT_CAPTURED = "PAYMENT.CAPTURE.COMPLETED"
EVENTS_FAILED = ("PAYMENT.CAPTURE.DENIED", "PAYMENT.CAPTURE.DECLINED")


def _bad_webhook(reason: str) -> HTTPException:
    # Raison journalisee pour la supervision, jamais renvoyee a l'emetteur
    logger.warning("Webhook PayPal refuse : %s", reason)
    return HTTPException(status.HTTP_400_BAD_REQUEST, "Webhook invalide.")


async def _raw_body(request: Request) -> bytes:
    # Corps brut : PayPal verifie la signature sur les octets exacts
    body = await request.body()
    if len(body) > MAX_WEBHOOK_BYTES:
        raise HTTPException(status.HTTP_413_CONTENT_TOO_LARGE, "Webhook trop gros.")
    return body


def _check_recent(transmission_time: str) -> None:
    try:
        sent_at = datetime.fromisoformat(transmission_time)
    except ValueError:
        raise _bad_webhook("date de transmission illisible") from None
    if sent_at.tzinfo is None:
        raise _bad_webhook("date de transmission sans fuseau")
    if abs(datetime.now(UTC) - sent_at) > MAX_WEBHOOK_AGE:
        raise _bad_webhook("message trop ancien ou date dans le futur")


def _payment_for_order(db: Session, order_id: str | None) -> models.Payment | None:
    if not order_id:
        return None
    # Meme verrou que _release_stale : un webhook et un remplacement de
    # paiement ne traitent jamais la meme ligne en meme temps
    return db.scalar(
        select(models.Payment)
        .where(models.Payment.paypal_order_id == order_id)
        .with_for_update()
    )


def _capture_order_id(resource: dict) -> str | None:
    """Commande PayPal liee a une capture (resource.supplementary_data)."""
    related = (resource.get("supplementary_data") or {}).get("related_ids") or {}
    return related.get("order_id")


def _on_order_approved(db: Session, resource: dict) -> None:
    """Le payeur a valide : on encaisse (la confirmation suit par webhook)."""
    payment = _payment_for_order(db, resource.get("id"))
    if payment is None or payment.status != models.PAYMENT_PENDING:
        # Paiement remplace ou deja traite : on n'encaisse jamais
        return
    if _other_captured(db, payment):
        # La mission est deja payee par un autre paiement : pas de second debit
        logger.warning("Commande %s validee apres paiement : non encaissee", payment.id)
        payment.status = models.PAYMENT_FAILED
        return
    # Cle distincte de la creation : une capture rejouee n'encaisse qu'une fois
    paypal_client.capture_order(
        order_id=payment.paypal_order_id,
        request_id=f"{payment.idempotency_key}-capture",
    )


def _on_capture_completed(db: Session, resource: dict) -> uuid.UUID | None:
    """Retourne l'id du paiement encaisse (pour le recu), sinon None."""
    payment = _payment_for_order(db, _capture_order_id(resource))
    if payment is None or payment.status == models.PAYMENT_CAPTURED:
        return None
    if payment.status != models.PAYMENT_PENDING:
        # Paiement remplace, mais le payeur avait valide l'ancienne commande :
        # l'argent est encaisse, il ne faut pas l'ignorer
        if _other_captured(db, payment):
            logger.error(
                "Double encaissement pour la mission %s (paiement %s) : "
                "remboursement manuel necessaire",
                payment.mission_id,
                payment.id,
            )
            return None
        for other in db.scalars(
            select(models.Payment).where(
                models.Payment.mission_id == payment.mission_id,
                models.Payment.id != payment.id,
                models.Payment.status == models.PAYMENT_PENDING,
            )
        ):
            # Le paiement plus recent ne doit plus pouvoir etre encaisse
            other.status = models.PAYMENT_FAILED
        db.flush()
        payment.status = models.PAYMENT_PENDING
    amount = resource.get("amount") or {}
    try:
        paid = Decimal(amount.get("value", ""))
    except ArithmeticError:
        paid = None
    if paid != payment.amount or amount.get("currency_code") != payment.currency:
        # Montant encaisse different de la mission : jamais marque paye
        logger.warning("Montant PayPal incoherent pour le paiement %s", payment.id)
        payment.status = models.PAYMENT_FAILED
        return None
    payment.status = models.PAYMENT_CAPTURED
    payment.captured_at = datetime.now(UTC)
    invoice = _invoice_for(db, payment.mission_id)
    try:
        if invoice is None:
            raise ValueError("Facture introuvable")
        # P3 passe la mission a "paid", journalise et ancre la preuve (commit)
        invoice_service.mark_invoice_paid(invoice.id, db)
    except (ValueError, invoice_service.PaymentNotApprovedError):
        # L'argent est encaisse : on garde la trace, un humain verifie
        logger.error("Paiement %s encaisse mais facture non marquee payee", payment.id)
    return payment.id


def _on_capture_failed(db: Session, resource: dict) -> None:
    payment = _payment_for_order(db, _capture_order_id(resource))
    if payment is not None and payment.status == models.PAYMENT_PENDING:
        payment.status = models.PAYMENT_FAILED


@router.post("/payments/paypal/webhook", include_in_schema=False)
def paypal_webhook(
    request: Request,
    background: BackgroundTasks,
    raw_body: bytes = Depends(_raw_body),
    db: Session = Depends(get_db),
):
    """Appele par PayPal (pas de JWT) : l'authenticite vient de la signature."""
    headers = {
        h: request.headers.get(h) for h in paypal_client.WEBHOOK_HEADERS.values()
    }
    if not all(headers.values()):
        raise _bad_webhook("en-tetes de signature manquants")
    _check_recent(headers["paypal-transmission-time"])
    try:
        authentic = paypal_client.verify_webhook(headers=headers, raw_body=raw_body)
    except paypal_client.PayPalError:
        # 5xx : PayPal renverra le webhook plus tard
        raise HTTPException(
            status.HTTP_502_BAD_GATEWAY, "Service de paiement indisponible."
        ) from None
    if not authentic:
        raise _bad_webhook("signature refusee par PayPal")

    event = json.loads(raw_body)
    event_id, event_type = event.get("id"), event.get("event_type", "")
    if not event_id:
        raise _bad_webhook("evenement sans identifiant")
    # Anti-rejeu : l'evenement est enregistre dans la meme transaction
    db.add(models.WebhookEvent(event_id=event_id, event_type=event_type[:64]))
    try:
        db.flush()
    except IntegrityError:
        db.rollback()
        return {"status": "deja traite"}

    resource = event.get("resource") or {}
    captured_id = None
    try:
        if event_type == EVENT_APPROVED:
            _on_order_approved(db, resource)
        elif event_type == EVENT_CAPTURED:
            captured_id = _on_capture_completed(db, resource)
        elif event_type in EVENTS_FAILED:
            _on_capture_failed(db, resource)
    except paypal_client.PayPalError:
        # Rien n'est enregistre : PayPal renverra l'evenement
        db.rollback()
        raise HTTPException(
            status.HTTP_502_BAD_GATEWAY, "Service de paiement indisponible."
        ) from None
    db.commit()
    if captured_id is not None:
        # Recu aux deux parties (EF-30), apres le commit et hors de la reponse
        background.add_task(receipt.send_receipts, captured_id)
    return {"status": "ok"}
