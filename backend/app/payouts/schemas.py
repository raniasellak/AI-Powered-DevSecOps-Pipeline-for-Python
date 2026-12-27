import re
from datetime import datetime

from pydantic import BaseModel, Field, field_validator

_IBAN_FORMAT = re.compile(r"^[A-Z]{2}\d{2}[A-Z0-9]{11,30}$")


def normalize_iban(value: str) -> str:
    """Majuscules, sans espaces ; refuse un IBAN mal forme ou dont la cle
    de controle (ISO 13616, modulo 97) est fausse."""
    iban = re.sub(r"\s+", "", value).upper()
    if not _IBAN_FORMAT.match(iban):
        raise ValueError("IBAN mal forme")
    digits = "".join(str(int(c, 36)) for c in iban[4:] + iban[:4])
    if int(digits) % 97 != 1:
        raise ValueError("IBAN invalide (cle de controle)")
    return iban


def mask_iban(iban: str) -> str:
    """Seuls le pays et les 4 derniers caracteres sont renvoyes."""
    return f"{iban[:2]}** **** **** {iban[-4:]}"


class PayoutAccountUpdate(BaseModel):
    holder_name: str = Field(min_length=2, max_length=120)
    iban: str = Field(max_length=42)
    # Code TOTP du titulaire : exige a chaque creation ou modification
    code: str = Field(pattern=r"^\d{6}$")

    @field_validator("iban")
    @classmethod
    def _check_iban(cls, value: str) -> str:
        return normalize_iban(value)


class PendingChangeRead(BaseModel):
    holder_name: str
    iban_masked: str
    effective_at: datetime


class PayoutAccountRead(BaseModel):
    holder_name: str
    iban_masked: str
    pending_change: PendingChangeRead | None
