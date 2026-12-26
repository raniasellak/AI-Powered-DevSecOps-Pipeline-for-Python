import uuid
from datetime import UTC, datetime

from sqlalchemy import DateTime, ForeignKey, String, Uuid
from sqlalchemy.orm import Mapped, mapped_column

from ..database import Base


def _utcnow() -> datetime:
    return datetime.now(UTC)


class PayoutAccount(Base):
    """Compte de versement du freelance (EF-31) : un seul par utilisateur.

    Une modification n'ecrase pas tout de suite le compte actif : elle est
    rangee dans les champs pending_* et ne prend effet qu'apres un delai,
    pendant lequel le titulaire, prevenu par email, peut l'annuler.
    """

    __tablename__ = "payout_accounts"

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    # unique : un seul compte de versement par utilisateur
    user_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("users.id"), unique=True)
    holder_name: Mapped[str] = mapped_column(String(120))
    iban: Mapped[str] = mapped_column(String(34))
    pending_holder_name: Mapped[str | None] = mapped_column(String(120), nullable=True)
    pending_iban: Mapped[str | None] = mapped_column(String(34), nullable=True)
    pending_effective_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=_utcnow
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=_utcnow
    )
