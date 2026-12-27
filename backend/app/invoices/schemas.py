import uuid
from datetime import datetime

from pydantic import BaseModel, ConfigDict


class InvoiceMissionRead(BaseModel):
    """Mission vue depuis l historique du freelance (nom distinct du MissionRead de P2)."""
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    title: str
    description: str | None
    amount: float
    status: str
    freelance_id: uuid.UUID
    client_id: uuid.UUID
    created_at: datetime
    delivered_at: datetime | None
    paid_at: datetime | None


class InvoiceRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    mission_id: uuid.UUID
    number: str
    amount: float
    tax_rate: float
    content_hash: str | None
    token_used: bool
    created_at: datetime


class InvoiceSummaryRead(InvoiceRead):
    """Facture enrichie pour l'affichage mobile/web (mission + preuve)."""
    mission_title: str
    mission_status: str
    currency: str = "MAD"
    paid_at: datetime | None = None
    has_proof: bool = False
    tx_hash: str | None = None


class InvoicePayLink(BaseModel):
    """Lien signé à usage limité envoyé au payeur."""
    pay_url: str
    expires_at: datetime


class AuditLogRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    seq: int
    actor_id: uuid.UUID
    action: str
    resource: str
    resource_id: str
    detail: str | None
    created_at: datetime
    prev_hash: str
    entry_hash: str


class AuditChainStatus(BaseModel):
    """Résultat de la vérification de la chaîne du journal d'audit."""
    entries: int
    valid: bool


class InvoiceIntegrity(BaseModel):
    """Résultat de la vérification d'une facture contre sa preuve ancrée."""
    invoice_id: uuid.UUID
    recomputed_hash: str
    stored_hash: str | None
    anchored_hash: str | None
    valid: bool


class BlockchainProofRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    invoice_id: uuid.UUID
    content_hash: str
    tx_hash: str
    anchored_at: datetime


class HistoryEntry(BaseModel):
    """Une entrée dans l'historique du freelance."""
    mission: InvoiceMissionRead
    invoice: InvoiceRead | None
    blockchain_proof: BlockchainProofRead | None
