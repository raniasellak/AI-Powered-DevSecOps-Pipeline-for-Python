import uuid
from datetime import datetime
from typing import Literal
from urllib.parse import urlparse

from pydantic import BaseModel, ConfigDict, EmailStr, Field, field_validator

# ---------------------------------------------------------------------------
# Auth
# ---------------------------------------------------------------------------

class UserCreate(BaseModel):
    email: EmailStr
    password: str = Field(min_length=12, max_length=128)
    role: Literal["freelance", "entreprise"] = "freelance"


class UserRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    email: EmailStr
    role: str
    is_email_verified: bool
    totp_enabled: bool
    created_at: datetime
    # Profil public
    display_name: str | None = None
    bio: str | None = None
    avatar_url: str | None = None
    location: str | None = None
    skills: str | None = None
    hourly_rate: str | None = None


class FreelancerPublicRead(BaseModel):
    """Profil public d'un freelance (sans email privé ni statut MFA)."""
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    display_name: str
    role: str
    bio: str | None = None
    avatar_url: str | None = None
    location: str | None = None
    skills: str | None = None
    hourly_rate: str | None = None
    created_at: datetime


class UserUpdateProfile(BaseModel):
    """Mise à jour partielle du profil (tous les champs optionnels)."""
    display_name: str | None = Field(default=None, max_length=120)
    bio: str | None = Field(default=None, max_length=500)
    avatar_url: str | None = Field(default=None, max_length=512)
    location: str | None = Field(default=None, max_length=120)
    skills: str | None = Field(default=None, max_length=500)
    hourly_rate: str | None = Field(default=None, max_length=20)

    @field_validator("avatar_url")
    @classmethod
    def validate_avatar_url(cls, value: str | None) -> str | None:
        if value is None:
            return None
        cleaned = value.strip()
        if not cleaned:
            return ""
        parsed = urlparse(cleaned)
        if parsed.scheme not in ("http", "https") or not parsed.netloc:
            raise ValueError("L'URL de l'avatar doit commencer par http:// ou https://.")
        return cleaned


class Token(BaseModel):
    access_token: str
    refresh_token: str
    token_type: str = "bearer"
    mfa_required: bool = False


class RefreshRequest(BaseModel):
    refresh_token: str = Field(min_length=20, max_length=200)


class MFASetupResponse(BaseModel):
    """Retourné lors de l'activation du TOTP : URI + secret brut pour affichage QR."""
    provisioning_uri: str
    secret: str


class MFAVerifyRequest(BaseModel):
    """Code TOTP à 6 chiffres envoyé par l'utilisateur pour confirmer/activer."""
    code: str = Field(min_length=6, max_length=6, pattern=r"^\d{6}$")


class MFALoginRequest(BaseModel):
    """Second facteur lors du login quand MFA est activé."""
    temp_token: str
    code: str = Field(min_length=6, max_length=6, pattern=r"^\d{6}$")


# ---------------------------------------------------------------------------
# Organisations
# ---------------------------------------------------------------------------

class OrgCreate(BaseModel):
    name: str = Field(min_length=2, max_length=255)


class OrgRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    name: str
    owner_id: uuid.UUID
    is_active: bool
    created_at: datetime


class MemberInvite(BaseModel):
    email: EmailStr
    org_role: Literal["manager", "finance"] = "manager"


class MemberRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    user_id: uuid.UUID
    org_role: str
    joined_at: datetime
    email: str | None = None
    display_name: str | None = None


# ---------------------------------------------------------------------------
# Journal des connexions
# ---------------------------------------------------------------------------

class LoginEventRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    email_attempted: str
    success: bool
    ip_address: str | None
    failure_reason: str | None
    created_at: datetime


# ---------------------------------------------------------------------------
# Mot de passe oublié
# ---------------------------------------------------------------------------

class ForgotPasswordRequest(BaseModel):
    email: EmailStr


class ResetPasswordRequest(BaseModel):
    token: str
    new_password: str = Field(min_length=12, max_length=128)


class ChangePasswordRequest(BaseModel):
    """Changement de mot de passe par un utilisateur connecté."""
    current_password: str = Field(min_length=1, max_length=128)
    new_password: str = Field(min_length=12, max_length=128)
