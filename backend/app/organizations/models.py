"""Organisations (entreprises) et membres avec leur role interne.

Version minimale ecrite par P2 pour pouvoir isoler les offres et missions
par organisation. Le module "organisations et roles" revient a P1 : il pourra
reprendre ce code, le deplacer et l'enrichir (invitations, MFA, journal).
"""

import uuid
from datetime import UTC, datetime

from sqlalchemy import DateTime, ForeignKey, String, UniqueConstraint, Uuid
from sqlalchemy.orm import Mapped, mapped_column

from ..database import Base

# Roles internes d'une entreprise (README, section RBAC)
OWNER = "owner"  # cree l'espace, gere les membres
MANAGER = "manager"  # publie les offres, choisit les freelances, confirme
FINANCE = "finance"  # approuve et declenche les paiements
ORG_ROLES = (OWNER, MANAGER, FINANCE)

# Roles autorises a recruter (publier, choisir, confirmer une livraison)
RECRUITER_ROLES = (OWNER, MANAGER)


def _utcnow() -> datetime:
    return datetime.now(UTC)


class Organization(Base):
    __tablename__ = "organizations"

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    name: Mapped[str] = mapped_column(String(200))
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=_utcnow
    )


class Membership(Base):
    __tablename__ = "memberships"
    __table_args__ = (UniqueConstraint("user_id", "organization_id"),)

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    user_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("users.id"), index=True)
    organization_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("organizations.id"), index=True
    )
    role: Mapped[str] = mapped_column(String(30))
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=_utcnow
    )
