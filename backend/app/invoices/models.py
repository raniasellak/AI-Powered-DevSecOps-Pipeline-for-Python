import uuid
from datetime import datetime, timezone

from sqlalchemy import DateTime, ForeignKey, Integer, Numeric, String, Text, Uuid, event
from sqlalchemy.orm import Mapped, mapped_column

from ..database import Base


def _utcnow() -> datetime:
    return datetime.now(timezone.utc)


class Mission(Base):
    __tablename__ = "missions"

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    title: Mapped[str] = mapped_column(String(255))
    description: Mapped[str] = mapped_column(Text, nullable=True)
    # montant figé à la création — ne peut plus changer
    amount: Mapped[float] = mapped_column(Numeric(10, 2))
    freelance_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("users.id"), index=True)
    client_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("users.id"), index=True)
    # pending | delivered | confirmed | invoiced | paid
    status: Mapped[str] = mapped_column(String(30), default="pending")
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_utcnow)
    delivered_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    paid_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)


class Invoice(Base):
    __tablename__ = "invoices"

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    mission_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("missions.id"), unique=True, index=True
    )
    number: Mapped[str] = mapped_column(String(30), unique=True)  # ex: INV-2024-0001
    amount: Mapped[float] = mapped_column(Numeric(10, 2))         # copié depuis la mission
    tax_rate: Mapped[float] = mapped_column(Numeric(5, 2), default=0.20)
    # SHA-256 du PDF de la facture (le PDF est généré de façon déterministe)
    content_hash: Mapped[str] = mapped_column(String(64), nullable=True)
    # token signé pour le lien de paiement à usage limité
    signed_token: Mapped[str] = mapped_column(String(256), nullable=True)
    token_expires_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    token_used: Mapped[bool] = mapped_column(default=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_utcnow)


class AuditLog(Base):
    """
    Journal d'audit en ajout seul — aucune mise à jour ni suppression.

    Les lignes forment une chaîne : chaque ligne stocke le hash de la précédente
    (prev_hash) et son propre hash (entry_hash). Modifier, supprimer ou insérer
    une ligne à la main casse la chaîne, ce que détecte verify_audit_chain().
    """
    __tablename__ = "audit_logs"

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    # position dans la chaîne : 1, 2, 3… (unique : pas deux « suites » possibles)
    seq: Mapped[int] = mapped_column(Integer, unique=True, index=True)
    actor_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("users.id"), index=True)
    action: Mapped[str] = mapped_column(String(100))   # ex: invoice.created, mission.paid
    resource: Mapped[str] = mapped_column(String(50))  # ex: invoice, mission
    resource_id: Mapped[str] = mapped_column(String(36))
    detail: Mapped[str | None] = mapped_column(Text, nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_utcnow)
    prev_hash: Mapped[str] = mapped_column(String(64))
    entry_hash: Mapped[str] = mapped_column(String(64))

    def hash_payload(self) -> dict:
        """Champs couverts par entry_hash (date ramenée en UTC sans fuseau)."""
        created = self.created_at
        if created.tzinfo is not None:
            created = created.astimezone(timezone.utc).replace(tzinfo=None)
        return {
            "seq": self.seq,
            "actor_id": str(self.actor_id),
            "resource": self.resource,
            "resource_id": self.resource_id,
            "detail": self.detail,
            "created_at": created.isoformat(),
        }


# Garde-fou applicatif : l'ORM refuse toute modification ou suppression.
# (La chaîne de hash détecte en plus les modifications faites directement en SQL.)
@event.listens_for(AuditLog, "before_update")
def _forbid_audit_update(mapper, connection, target):
    raise PermissionError("Journal d'audit en ajout seul : modification interdite")


@event.listens_for(AuditLog, "before_delete")
def _forbid_audit_delete(mapper, connection, target):
    raise PermissionError("Journal d'audit en ajout seul : suppression interdite")


class BlockchainProof(Base):
    """Preuve d'ancrage du hash d'une facture (simulé en sandbox)."""
    __tablename__ = "blockchain_proofs"

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    invoice_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("invoices.id"), unique=True, index=True
    )
    content_hash: Mapped[str] = mapped_column(String(64))
    # en prod : tx_hash de la blockchain ; en sandbox : hash simulé
    tx_hash: Mapped[str] = mapped_column(String(128))
    anchored_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_utcnow)
