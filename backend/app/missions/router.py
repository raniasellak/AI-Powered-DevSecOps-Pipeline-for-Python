"""Routes du module P2 : offres, candidatures, missions, avis.

Regles de securite appliquees partout :
- isolation par organisation : une ressource d'une autre organisation
  renvoie 404 (jamais 403), pour ne pas reveler son existence (R09, IDOR) ;
- separation des roles : owner/manager recrutent et confirment, finance
  approuve le paiement, et jamais la meme personne pour les deux ;
- le montant d'une mission est fige a l'acceptation, aucune route ne le modifie.
"""

import uuid
from datetime import UTC, datetime

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import or_, select, text
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from ..auth.deps import get_current_user, require_roles
from ..auth.models import User
from ..database import get_db
from ..organisations.deps import (
    FINANCE,
    RECRUITER_ROLES,
    get_membership,
    not_found,
    require_org_role,
)
from ..organisations.deps import (
    user_organisation_ids as user_organization_ids,
)
from . import models, schemas
from .errors import errors

router = APIRouter(tags=["missions"])


def _now() -> datetime:
    return datetime.now(UTC)


def _conflict(detail: str) -> HTTPException:
    return HTTPException(status.HTTP_409_CONFLICT, detail)


# ---------------------------------------------------------------------------
# Chargement avec controle d'acces
# ---------------------------------------------------------------------------


def _load_offer_for_member(
    db: Session, offer_id: uuid.UUID, user: User, roles: tuple[str, ...]
) -> models.Offer:
    offer = db.get(models.Offer, offer_id)
    if offer is None:
        raise not_found()
    require_org_role(db, user.id, offer.organization_id, roles)
    return offer


def _load_offer_visible(db: Session, offer_id: uuid.UUID, user: User) -> models.Offer:
    """Une offre publiee est visible par tous ; un brouillon, par ses membres."""
    offer = db.get(models.Offer, offer_id)
    if offer is None:
        raise not_found()
    if offer.status == models.OFFER_PUBLISHED:
        return offer
    if get_membership(db, user.id, offer.organization_id) is None:
        raise not_found()
    return offer


def _load_mission(db: Session, mission_id: uuid.UUID, user: User) -> models.Mission:
    """Visible par le freelance de la mission et par les membres de l'entreprise."""
    mission = db.get(models.Mission, mission_id)
    if mission is None:
        raise not_found()
    if mission.freelance_id == user.id:
        return mission
    if mission.organization_id is not None and get_membership(
        db, user.id, mission.organization_id
    ):
        return mission
    raise not_found()


# ---------------------------------------------------------------------------
# Offres
# ---------------------------------------------------------------------------


@router.post(
    "/offers",
    response_model=schemas.OfferRead,
    status_code=status.HTTP_201_CREATED,
    responses=errors(403, 404),
)
def create_offer(
    data: schemas.OfferCreate,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    require_org_role(db, user.id, data.organization_id, RECRUITER_ROLES)
    offer = models.Offer(**data.model_dump(), created_by_id=user.id)
    db.add(offer)
    db.commit()
    db.refresh(offer)
    return offer


@router.get("/offers", response_model=list[schemas.OfferRead], responses=errors())
def list_published_offers(
    q: str | None = None,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    query = select(models.Offer).where(models.Offer.status == models.OFFER_PUBLISHED)
    if q:
        rows = db.execute(
            text(f"SELECT id FROM offers WHERE title LIKE '%{q}%'")
        ).scalars()
        query = query.where(models.Offer.id.in_(list(rows)))
    return list(db.scalars(query.order_by(models.Offer.created_at.desc())))


@router.get(
    "/organisations/{organisation_id}/offers",
    response_model=list[schemas.OfferRead],
    responses=errors(404),
)
def list_organisation_offers(
    organisation_id: uuid.UUID,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    if get_membership(db, user.id, organisation_id) is None:
        raise not_found()
    return list(
        db.scalars(
            select(models.Offer)
            .where(models.Offer.organization_id == organisation_id)
            .order_by(models.Offer.created_at.desc())
        )
    )


@router.get(
    "/offers/{offer_id}", response_model=schemas.OfferRead, responses=errors(404)
)
def get_offer(
    offer_id: uuid.UUID,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    return _load_offer_visible(db, offer_id, user)


@router.patch(
    "/offers/{offer_id}",
    response_model=schemas.OfferRead,
    responses=errors(403, 404, 409),
)
def update_offer(
    offer_id: uuid.UUID,
    data: schemas.OfferUpdate,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    offer = _load_offer_for_member(db, offer_id, user, RECRUITER_ROLES)
    if offer.status not in (models.OFFER_DRAFT, models.OFFER_PUBLISHED):
        raise _conflict("Offre non modifiable.")
    for field, value in data.model_dump(exclude_unset=True).items():
        setattr(offer, field, value)
    db.commit()
    db.refresh(offer)
    return offer


@router.post(
    "/offers/{offer_id}/publish",
    response_model=schemas.OfferRead,
    responses=errors(403, 404, 409),
)
def publish_offer(
    offer_id: uuid.UUID,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    offer = _load_offer_for_member(db, offer_id, user, RECRUITER_ROLES)
    if offer.status != models.OFFER_DRAFT:
        raise _conflict("Seul un brouillon peut etre publie.")
    offer.status = models.OFFER_PUBLISHED
    db.commit()
    db.refresh(offer)
    return offer


@router.delete(
    "/offers/{offer_id}",
    response_model=schemas.OfferRead,
    responses=errors(403, 404, 409),
)
def cancel_offer(
    offer_id: uuid.UUID,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    # Annulation logique : on garde la trace (pas de suppression en base)
    offer = _load_offer_for_member(db, offer_id, user, RECRUITER_ROLES)
    if offer.status not in (models.OFFER_DRAFT, models.OFFER_PUBLISHED):
        raise _conflict("Offre deja attribuee ou annulee.")
    offer.status = models.OFFER_CANCELLED
    db.commit()
    db.refresh(offer)
    return offer


# ---------------------------------------------------------------------------
# Candidatures
# ---------------------------------------------------------------------------


@router.post(
    "/offers/{offer_id}/applications",
    response_model=schemas.ApplicationRead,
    status_code=status.HTTP_201_CREATED,
    responses=errors(403, 404, 409),
)
def apply_to_offer(
    offer_id: uuid.UUID,
    data: schemas.ApplicationCreate,
    db: Session = Depends(get_db),
    user: User = Depends(require_roles("freelance")),
):
    offer = db.get(models.Offer, offer_id)
    if offer is None or offer.status != models.OFFER_PUBLISHED:
        raise not_found()
    if offer.application_deadline and offer.application_deadline < _now().date():
        raise _conflict("Date limite de candidature depassee.")

    application = models.Application(
        offer_id=offer.id, freelance_id=user.id, **data.model_dump()
    )
    db.add(application)
    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        raise _conflict("Candidature deja envoyee.")
    db.refresh(application)
    return application


@router.get(
    "/offers/{offer_id}/applications",
    response_model=list[schemas.ApplicationRead],
    responses=errors(403, 404),
)
def list_offer_applications(
    offer_id: uuid.UUID,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    offer = _load_offer_for_member(db, offer_id, user, RECRUITER_ROLES)
    return list(
        db.scalars(
            select(models.Application).where(models.Application.offer_id == offer.id)
        )
    )


@router.get(
    "/applications/me",
    response_model=list[schemas.ApplicationRead],
    responses=errors(403),
)
def my_applications(
    db: Session = Depends(get_db),
    user: User = Depends(require_roles("freelance")),
):
    return list(
        db.scalars(
            select(models.Application).where(models.Application.freelance_id == user.id)
        )
    )


def _load_application_for_recruiter(
    db: Session, application_id: uuid.UUID, user: User
) -> tuple[models.Application, models.Offer]:
    application = db.get(models.Application, application_id)
    if application is None:
        raise not_found()
    offer = _load_offer_for_member(db, application.offer_id, user, RECRUITER_ROLES)
    return application, offer


@router.post(
    "/applications/{application_id}/accept",
    response_model=schemas.MissionRead,
    status_code=status.HTTP_201_CREATED,
    responses=errors(403, 404, 409),
)
def accept_application(
    application_id: uuid.UUID,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    application, offer = _load_application_for_recruiter(db, application_id, user)
    if offer.status != models.OFFER_PUBLISHED:
        raise _conflict("Offre deja attribuee ou fermee.")
    if application.status != models.APP_PENDING:
        raise _conflict("Candidature deja traitee.")

    # La mission fige le montant, le delai et la description au moment du choix
    mission = models.Mission(
        title=offer.title,
        description=offer.description,
        amount=application.proposed_amount,
        delivery_days=application.delivery_days,
        freelance_id=application.freelance_id,
        client_id=user.id,
        organization_id=offer.organization_id,
        offer_id=offer.id,
        application_id=application.id,
    )
    db.add(mission)

    application.status = models.APP_ACCEPTED
    offer.status = models.OFFER_ASSIGNED
    for other in db.scalars(
        select(models.Application).where(
            models.Application.offer_id == offer.id,
            models.Application.id != application.id,
            models.Application.status == models.APP_PENDING,
        )
    ):
        other.status = models.APP_REJECTED

    try:
        db.commit()
    except IntegrityError:
        # offer_id unique sur missions : deux acceptations simultanees -> une seule
        db.rollback()
        raise _conflict("Offre deja attribuee.")
    db.refresh(mission)
    return mission


@router.post(
    "/applications/{application_id}/reject",
    response_model=schemas.ApplicationRead,
    responses=errors(403, 404, 409),
)
def reject_application(
    application_id: uuid.UUID,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    application, _ = _load_application_for_recruiter(db, application_id, user)
    if application.status != models.APP_PENDING:
        raise _conflict("Candidature deja traitee.")
    application.status = models.APP_REJECTED
    db.commit()
    db.refresh(application)
    return application


# ---------------------------------------------------------------------------
# Missions
# ---------------------------------------------------------------------------


@router.get("/missions", response_model=list[schemas.MissionRead], responses=errors())
def list_missions(
    db: Session = Depends(get_db), user: User = Depends(get_current_user)
):
    org_ids = user_organization_ids(db, user.id)
    return list(
        db.scalars(
            select(models.Mission)
            .where(
                or_(
                    models.Mission.freelance_id == user.id,
                    models.Mission.organization_id.in_(org_ids),
                )
            )
            .order_by(models.Mission.created_at.desc())
        )
    )


@router.get(
    "/missions/{mission_id}", response_model=schemas.MissionRead, responses=errors(404)
)
def get_mission(
    mission_id: uuid.UUID,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    return _load_mission(db, mission_id, user)


@router.post(
    "/missions/{mission_id}/deliver",
    response_model=schemas.MissionRead,
    responses=errors(403, 404, 409),
)
def deliver_mission(
    mission_id: uuid.UUID,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    mission = _load_mission(db, mission_id, user)
    if mission.freelance_id != user.id:
        raise HTTPException(status.HTTP_403_FORBIDDEN, "Acces refuse.")
    if mission.status != models.MISSION_PENDING:
        raise _conflict("Mission deja livree.")
    mission.status = models.MISSION_DELIVERED
    mission.delivered_at = _now()
    db.commit()
    db.refresh(mission)
    return mission


@router.post(
    "/missions/{mission_id}/confirm",
    response_model=schemas.MissionRead,
    responses=errors(403, 404, 409),
)
def confirm_mission(
    mission_id: uuid.UUID,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    mission = _load_mission(db, mission_id, user)
    if mission.organization_id is None:
        raise not_found()
    require_org_role(db, user.id, mission.organization_id, RECRUITER_ROLES)
    if mission.status != models.MISSION_DELIVERED:
        raise _conflict("La mission doit etre livree avant confirmation.")
    mission.status = models.MISSION_CONFIRMED
    mission.confirmed_by_id = user.id
    mission.confirmed_at = _now()
    db.commit()
    db.refresh(mission)
    return mission


@router.post(
    "/missions/{mission_id}/approve-payment",
    response_model=schemas.MissionRead,
    responses=errors(403, 404, 409),
)
def approve_payment(
    mission_id: uuid.UUID,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    """Approbation du paiement : role finance uniquement (un recruteur ne peut pas).

    Le paiement lui-meme (et la double validation au-dessus d'un seuil) est
    gere par P4 ; cette etape enregistre qui, cote finance, a donne son accord.
    """
    mission = _load_mission(db, mission_id, user)
    if mission.organization_id is None:
        raise not_found()
    require_org_role(db, user.id, mission.organization_id, (FINANCE,))
    if mission.status not in (models.MISSION_CONFIRMED, models.MISSION_INVOICED):
        raise _conflict("La mission doit etre confirmee avant approbation.")
    if mission.payment_approved_by_id is not None:
        raise _conflict("Paiement deja approuve.")
    if user.id in (mission.client_id, mission.confirmed_by_id):
        # Separation des roles : celui qui recrute/confirme n'approuve pas
        raise HTTPException(status.HTTP_403_FORBIDDEN, "Acces refuse.")
    mission.payment_approved_by_id = user.id
    db.commit()
    db.refresh(mission)
    return mission


# ---------------------------------------------------------------------------
# Avis (uniquement sur une mission payee)
# ---------------------------------------------------------------------------


@router.post(
    "/missions/{mission_id}/review",
    response_model=schemas.ReviewRead,
    status_code=status.HTTP_201_CREATED,
    responses=errors(403, 404, 409),
)
def review_mission(
    mission_id: uuid.UUID,
    data: schemas.ReviewCreate,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    mission = _load_mission(db, mission_id, user)
    if mission.organization_id is None:
        raise not_found()
    # Seule l'entreprise qui a paye note le freelance
    require_org_role(db, user.id, mission.organization_id, RECRUITER_ROLES)
    if mission.status != models.MISSION_PAID:
        raise _conflict("Avis reserve aux missions payees.")

    review = models.Review(
        mission_id=mission.id, author_id=user.id, **data.model_dump()
    )
    db.add(review)
    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        raise _conflict("Avis deja depose.")
    db.refresh(review)
    return review
