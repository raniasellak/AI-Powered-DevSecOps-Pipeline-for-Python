import uuid
from datetime import datetime
from decimal import Decimal

from pydantic import BaseModel, ConfigDict


class PaymentRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    mission_id: uuid.UUID
    amount: Decimal
    currency: str
    status: str
    approve_url: str | None
    created_at: datetime
    captured_at: datetime | None
