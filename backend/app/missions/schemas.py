import uuid
from datetime import UTC, date, datetime
from decimal import Decimal

from pydantic import BaseModel, ConfigDict, Field, model_validator

# Montant : strictement positif, 2 decimales, plafonne (Numeric(10, 2))
Amount = Field(gt=0, max_digits=10, decimal_places=2)


class OfferCreate(BaseModel):
    # extra="forbid" : impossible d'injecter status, organization_id, etc.
    model_config = ConfigDict(extra="forbid")

    organization_id: uuid.UUID
    title: str = Field(min_length=3, max_length=200)
    description: str = Field(min_length=10, max_length=5000)
    category: str | None = Field(default=None, max_length=100)
    budget: Decimal = Amount
    delivery_days: int = Field(gt=0, le=365)
    application_deadline: date | None = None


class OfferUpdate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    title: str | None = Field(default=None, min_length=3, max_length=200)
    description: str | None = Field(default=None, min_length=10, max_length=5000)
    category: str | None = Field(default=None, max_length=100)
    budget: Decimal | None = Field(default=None, gt=0, max_digits=10, decimal_places=2)
    delivery_days: int | None = Field(default=None, gt=0, le=365)
    application_deadline: date | None = None


class OfferRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    organization_id: uuid.UUID
    title: str
    description: str
    category: str | None
    budget: Decimal
    delivery_days: int
    application_deadline: date | None
    status: str
    created_at: datetime

    @model_validator(mode="after")
    def _expired(self) -> "OfferRead":
        # Une offre publiee dont la date limite est passee est affichee "expired"
        if (
            self.status == "published"
            and self.application_deadline is not None
            and self.application_deadline < datetime.now(UTC).date()
        ):
            self.status = "expired"
        return self


class ApplicationCreate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    message: str = Field(min_length=10, max_length=3000)
    proposed_amount: Decimal = Amount
    delivery_days: int = Field(gt=0, le=365)


class ApplicationRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    offer_id: uuid.UUID
    freelance_id: uuid.UUID
    message: str
    proposed_amount: Decimal
    delivery_days: int
    status: str
    created_at: datetime


class MissionRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    title: str
    description: str | None
    amount: Decimal
    freelance_id: uuid.UUID
    client_id: uuid.UUID
    organization_id: uuid.UUID | None
    offer_id: uuid.UUID | None
    delivery_days: int | None
    status: str
    payment_approved_by_id: uuid.UUID | None
    payment_approved_at: datetime | None
    created_at: datetime
    delivered_at: datetime | None
    confirmed_at: datetime | None
    paid_at: datetime | None


class ReviewCreate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    rating: int = Field(ge=1, le=5)
    comment: str | None = Field(default=None, max_length=2000)


class ReviewRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    mission_id: uuid.UUID
    author_id: uuid.UUID
    rating: int
    comment: str | None
    created_at: datetime
