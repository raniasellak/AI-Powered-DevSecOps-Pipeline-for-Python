import uuid

from fastapi import HTTPException, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from .models import Membership


def not_found() -> HTTPException:
    # 404 plutot que 403 : on ne revele pas l'existence d'une ressource
    # appartenant a une autre organisation (anti-enumeration, IDOR).
    return HTTPException(status.HTTP_404_NOT_FOUND, "Ressource introuvable.")


def get_membership(
    db: Session, user_id: uuid.UUID, organization_id: uuid.UUID
) -> Membership | None:
    return db.scalar(
        select(Membership).where(
            Membership.user_id == user_id,
            Membership.organization_id == organization_id,
        )
    )


def require_org_role(
    db: Session,
    user_id: uuid.UUID,
    organization_id: uuid.UUID,
    roles: tuple[str, ...],
) -> Membership:
    """Verifie que l'utilisateur est membre de l'organisation avec un des roles.

    - pas membre du tout -> 404 (il ne doit pas savoir que la ressource existe)
    - membre sans le bon role -> 403
    """
    membership = get_membership(db, user_id, organization_id)
    if membership is None:
        raise not_found()
    if membership.role not in roles:
        raise HTTPException(status.HTTP_403_FORBIDDEN, "Acces refuse.")
    return membership


def user_organization_ids(db: Session, user_id: uuid.UUID) -> list[uuid.UUID]:
    return list(
        db.scalars(
            select(Membership.organization_id).where(Membership.user_id == user_id)
        )
    )
