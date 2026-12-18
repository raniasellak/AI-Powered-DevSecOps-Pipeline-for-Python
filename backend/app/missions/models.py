"""Offres, candidatures, missions et avis (module P2).

Mission est la table partagee avec P3 (factures) et P4 (paiement) :
les colonnes et statuts reprennent ceux attendus par app/invoices/service.py
(title, description, amount, freelance_id, client_id, status, delivered_at,
paid_at). P3 doit importer Mission depuis ce module au lieu de la redefinir.
"""

import uuid
from datetime import UTC, date, datetime
from decimal import Decimal

from sqlalchemy import (
    CheckConstraint,
    Date,
    DateTime,
    ForeignKey,
    Integer,
    Numeric,
    String,
    Text,
    UniqueConstraint,
    Uuid,
)
from sqlalchemy.orm import Mapped, mapped_column

from ..database import Base

# Cycle de vie d'une offre
OFFER_DRAFT = "draft"
OFFER_PUBLISHED = "published"
OFFER_ASSIGNED = "assigned"  # un freelance a ete choisi, la mission existe
OFFER_CANCELLED = "cancelled"
# Statut calcule a la lecture (jamais stocke) : offre publiee dont la date
# limite de candidature est depassee.
OFFER_EXPIRED = "expired"

# Statut d'une candidature
APP_PENDING = "pending"
APP_ACCEPTED = "accepted"
APP_REJECTED = "rejected"

# Statut d'une mission (contrat avec P3 et P4)
MISSION_PENDING = "pending"  # en cours de realisation
MISSION_DELIVERED = "delivered"  # le freelance a livre (hors application)
MISSION_CONFIRMED = "confirmed"  # l'entreprise confirme la livraison
MISSION_INVOICED = "invoiced"  # facture generee par P3
MISSION_PAID = "paid"  # paiement confirme par le webhook de P4


def _utcnow() -> datetime:
    return datetime.now(UTC)


class Offer(Base):
    __tablename__ = "offers"
    __table_args__ = (CheckConstraint("budget > 0", name="offer_budget_positive"),)

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    organization_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("organisations.id"), index=True
    )
    created_by_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("users.id"))
    title: Mapped[str] = mapped_column(String(200))
    description: Mapped[str] = mapped_column(Text)
    category: Mapped[str | None] = mapped_column(String(100), nullable=True)
    budget: Mapped[Decimal] = mapped_column(Numeric(10, 2))
    delivery_days: Mapped[int] = mapped_column(Integer)
    application_deadline: Mapped[date | None] = mapped_column(Date, nullable=True)
    status: Mapped[str] = mapped_column(String(20), default=OFFER_DRAFT, index=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=_utcnow
    )


class Application(Base):
    __tablename__ = "applications"
    # Une seule candidature par freelance et par offre
    __table_args__ = (
        UniqueConstraint("offer_id", "freelance_id"),
        CheckConstraint("proposed_amount > 0", name="application_amount_positive"),
    )

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    offer_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("offers.id"), index=True)
    freelance_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("users.id"), index=True)
    message: Mapped[str] = mapped_column(Text)
    proposed_amount: Mapped[Decimal] = mapped_column(Numeric(10, 2))
    delivery_days: Mapped[int] = mapped_column(Integer)
    status: Mapped[str] = mapped_column(String(20), default=APP_PENDING)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=_utcnow
    )


class Mission(Base):
    __tablename__ = "missions"
    __table_args__ = (CheckConstraint("amount > 0", name="mission_amount_positive"),)

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    title: Mapped[str] = mapped_column(String(255))
    description: Mapped[str | None] = mapped_column(Text, nullable=True)
    # Montant fige a l'acceptation de la candidature : aucune route ne le modifie
    amount: Mapped[Decimal] = mapped_column(Numeric(10, 2))
    freelance_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("users.id"), index=True)
    # Membre de l'entreprise qui a accepte la candidature
    client_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("users.id"), index=True)
    organization_id: Mapped[uuid.UUID | None] = mapped_column(
        ForeignKey("organisations.id"), index=True, nullable=True
    )
    offer_id: Mapped[uuid.UUID | None] = mapped_column(
        ForeignKey("offers.id"), unique=True, nullable=True
    )
    application_id: Mapped[uuid.UUID | None] = mapped_column(
        ForeignKey("applications.id"), unique=True, nullable=True
    )
    delivery_days: Mapped[int | None] = mapped_column(Integer, nullable=True)
    # pending | delivered | confirmed | invoiced | paid
    status: Mapped[str] = mapped_column(String(30), default=MISSION_PENDING)
    confirmed_by_id: Mapped[uuid.UUID | None] = mapped_column(
        ForeignKey("users.id"), nullable=True
    )
    # Approbation du paiement par le role finance (separation des roles)
    payment_approved_by_id: Mapped[uuid.UUID | None] = mapped_column(
        ForeignKey("users.id"), nullable=True
    )
    # Horodatage de l'approbation (tracabilite, menace M06)
    payment_approved_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=_utcnow
    )
    delivered_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )
    confirmed_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )
    paid_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )


class Review(Base):
    __tablename__ = "reviews"
    __table_args__ = (CheckConstraint("rating BETWEEN 1 AND 5", name="review_rating"),)

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    # Un seul avis par mission
    mission_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("missions.id"), unique=True
    )
    author_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("users.id"))
    rating: Mapped[int] = mapped_column(Integer)
    comment: Mapped[str | None] = mapped_column(Text, nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=_utcnow
    )
