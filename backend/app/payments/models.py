"""Paiements des missions via PayPal sandbox (module P4).

Une ligne par tentative de paiement. La mission ne passe a "paid" que
lorsque le webhook PayPal signe confirme la capture (MISSION_PAID dans
missions/models.py). Le score de fraude alerte mais ne bloque jamais.
"""

import uuid
from datetime import UTC, datetime
from decimal import Decimal

from sqlalchemy import (
    CheckConstraint,
    DateTime,
    ForeignKey,
    Index,
    Integer,
    Numeric,
    String,
    Text,
    Uuid,
    text,
)
from sqlalchemy.orm import Mapped, mapped_column

from ..database import Base

# Statut d'un paiement
PAYMENT_PENDING = "pending"  # commande PayPal creee, en attente du payeur
PAYMENT_CAPTURED = "captured"  # capture confirmee par le webhook PayPal signe
PAYMENT_FAILED = "failed"  # refuse ou annule cote PayPal
PAYMENT_STATUSES = (PAYMENT_PENDING, PAYMENT_CAPTURED, PAYMENT_FAILED)
# Un seul paiement ouvert par mission ; un echec libere la place
_OPEN_PAYMENT = text("status IN ('pending', 'captured')")


def _utcnow() -> datetime:
    return datetime.now(UTC)


class Payment(Base):
    __tablename__ = "payments"
    __table_args__ = (
        CheckConstraint("amount > 0", name="payment_amount_positive"),
        CheckConstraint(
            "status IN ('pending', 'captured', 'failed')", name="payment_status_valid"
        ),
        CheckConstraint(
            "fraud_score IS NULL OR (fraud_score >= 0 AND fraud_score <= 100)",
            name="payment_fraud_score_range",
        ),
        # Deux requetes simultanees ne peuvent pas creer deux paiements
        Index(
            "uq_payment_open_per_mission",
            "mission_id",
            unique=True,
            sqlite_where=_OPEN_PAYMENT,
            postgresql_where=_OPEN_PAYMENT,
        ),
    )

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    mission_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("missions.id"), index=True)
    # Copie du montant de la mission cote serveur : jamais lu depuis le client
    amount: Mapped[Decimal] = mapped_column(Numeric(10, 2))
    currency: Mapped[str] = mapped_column(String(3))
    # pending | captured | failed
    status: Mapped[str] = mapped_column(String(20), default=PAYMENT_PENDING)
    # Une meme cle = un seul paiement (double clic, requete rejouee)
    idempotency_key: Mapped[str] = mapped_column(String(64), unique=True)
    paypal_order_id: Mapped[str | None] = mapped_column(
        String(64), unique=True, nullable=True
    )
    # Lien PayPal ou le payeur valide (renvoye a nouveau en cas de double clic)
    approve_url: Mapped[str | None] = mapped_column(String(500), nullable=True)
    # Membre finance qui a declenche le paiement
    created_by_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("users.id"))
    # 0 a 100 ; un score eleve declenche une alerte, pas un blocage
    fraud_score: Mapped[int | None] = mapped_column(Integer, nullable=True)
    fraud_reasons: Mapped[str | None] = mapped_column(Text, nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=_utcnow
    )
    captured_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )


class SecondApproval(Base):
    """Deuxieme accord finance pour les gros montants (principe des 4 yeux).

    Le premier accord est Mission.payment_approved_by_id (module P2).
    """

    __tablename__ = "payment_second_approvals"

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    # Un seul deuxieme accord par mission
    mission_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("missions.id"), unique=True
    )
    approved_by_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("users.id"))
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=_utcnow
    )


class WebhookEvent(Base):
    """Evenements PayPal deja traites (anti-rejeu).

    Un meme evenement renvoye par PayPal ou rejoue par un attaquant
    bute sur la contrainte unique et n'est jamais traite deux fois.
    """

    __tablename__ = "paypal_webhook_events"

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    event_id: Mapped[str] = mapped_column(String(64), unique=True)
    event_type: Mapped[str] = mapped_column(String(64))
    received_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=_utcnow
    )
