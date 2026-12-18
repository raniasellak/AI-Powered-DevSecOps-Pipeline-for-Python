"""
Helpers de controle d acces pour le module organisations.
Compatible avec l interface attendue par missions/router.py.
"""

import uuid

from fastapi import HTTPException, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from ..auth.models import Organisation, OrganisationMember

# Re-export des constantes de roles pour les modules qui les importent
OWNER = "owner"
MANAGER = "manager"
FINANCE = "finance"
ORG_ROLES = (OWNER, MANAGER, FINANCE)
RECRUITER_ROLES = (OWNER, MANAGER)


def not_found() -> HTTPException:
    # 404 plutot que 403 : on ne revele pas l existence d une ressource
    # appartenant a une autre organisation (anti-enumeration, IDOR, R09).
    return HTTPException(status.HTTP_404_NOT_FOUND, "Ressource introuvable.")


def get_membership(
    db: Session, user_id: uuid.UUID, organisation_id: uuid.UUID
) -> OrganisationMember | None:
    return db.scalar(
        select(OrganisationMember).where(
            OrganisationMember.user_id == user_id,
            OrganisationMember.organisation_id == organisation_id,
        )
    )


def require_org_role(
    db: Session,
    user_id: uuid.UUID,
    organisation_id: uuid.UUID,
    roles: tuple[str, ...],
) -> OrganisationMember:
    """Verifie que l utilisateur est membre avec un des roles.

    - pas membre -> 404 (ne revele pas l existence de la ressource)
    - membre sans le bon role -> 403
    """
    membership = get_membership(db, user_id, organisation_id)
    if membership is None:
        raise not_found()
    if membership.org_role not in roles:
        raise HTTPException(status.HTTP_403_FORBIDDEN, "Acces refuse.")
    return membership


def user_organisation_ids(db: Session, user_id: uuid.UUID) -> list[uuid.UUID]:
    return list(
        db.scalars(
            select(OrganisationMember.organisation_id).where(
                OrganisationMember.user_id == user_id
            )
        )
    )


# Alias pour compatibilite avec missions/router.py qui importe user_organization_ids
user_organization_ids_alias = user_organisation_ids
