import uuid
from datetime import datetime
from decimal import Decimal

from pydantic import BaseModel, ConfigDict, Field


class AdminOverview(BaseModel):
    users_total: int
    users_suspended: int
    payments_by_status: dict[str, int]
    # Montants encaisses, par devise (jamais additionnes entre devises)
    captured_totals: dict[str, Decimal]
    fraud_alerts: int
    fraud_alert_threshold: int
    audit_entries: int
    audit_chain_valid: bool


class AdminUserRead(BaseModel):
    """Compte vu par l'admin : jamais le hash du mot de passe ni le secret TOTP."""

    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    email: str
    display_name: str | None
    role: str
    is_active: bool
    is_email_verified: bool
    totp_enabled: bool
    created_at: datetime


class UserStatusUpdate(BaseModel):
    active: bool
    # Motif obligatoire : il est ecrit dans le journal d'audit chaine
    reason: str = Field(min_length=3, max_length=200)


class AdminPaymentRead(BaseModel):
    id: uuid.UUID
    mission_id: uuid.UUID
    mission_title: str
    amount: Decimal
    currency: str
    status: str
    fraud_score: int | None
    fraud_reasons: list[str]
    created_at: datetime
    captured_at: datetime | None


class AuditEntryRead(BaseModel):
    seq: int
    actor_email: str | None
    action: str
    resource: str
    resource_id: str
    detail: str | None
    created_at: datetime


class AuditLogPage(BaseModel):
    chain_valid: bool
    entries: int
    items: list[AuditEntryRead]
