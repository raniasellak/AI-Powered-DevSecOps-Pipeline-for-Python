"""Routes du module P4 : paiement d'une mission via PayPal sandbox.

Regles de securite :
- seul un membre finance de l'entreprise paie, et jamais celui qui a
  recrute ou confirme (separation des roles) ;
- le montant vient de la mission en base : le client n'envoie aucun montant ;
- un seul paiement ouvert par mission : un double clic renvoie le meme ;
- la mission ne devient "paid" qu'au webhook PayPal signe (etape suivante).
"""

import uuid

from fastapi import APIRouter, Depends, HTTPException, Response, status
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from ..auth.deps import get_current_user
from ..auth.models import User
from ..config import settings
from ..database import get_db
from ..missions import models as mission_models
from ..organizations.deps import not_found, require_org_role
from ..organizations.models import FINANCE
from . import models, paypal_client, schemas

router = APIRouter(tags=["payments"])

PAYABLE_STATUSES = (mission_models.MISSION_CONFIRMED, mission_models.MISSION_INVOICED)


def _conflict(detail: str) -> HTTPException:
    return HTTPException(status.HTTP_409_CONFLICT, detail)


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
    mission = db.get(mission_models.Mission, mission_id)
    if mission is None or mission.organization_id is None:
        raise not_found()
    # Non-membre -> 404, membre sans role finance -> 403
    require_org_role(db, user.id, mission.organization_id, (FINANCE,))
    if user.id in (mission.client_id, mission.confirmed_by_id):
        raise HTTPException(status.HTTP_403_FORBIDDEN, "Acces refuse.")

    existing = _open_payment(db, mission.id)
    if mission.status == mission_models.MISSION_PAID or (
        existing is not None and existing.status == models.PAYMENT_CAPTURED
    ):
        raise _conflict("Mission deja payee.")
    if existing is not None:
        # Double clic ou nouvel essai : meme paiement, aucun second debit
        response.status_code = status.HTTP_200_OK
        return existing
    if mission.status not in PAYABLE_STATUSES:
        raise _conflict("La mission doit etre confirmee avant paiement.")
    if mission.payment_approved_by_id is None:
        raise _conflict("Le paiement doit d'abord etre approuve par la finance.")

    payment = models.Payment(
        mission_id=mission.id,
        amount=mission.amount,
        currency=settings.payment_currency,
        idempotency_key=uuid.uuid4().hex,
        created_by_id=user.id,
    )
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

    payment.paypal_order_id = order.id
    payment.approve_url = order.approve_url
    db.commit()
    db.refresh(payment)
    return payment
