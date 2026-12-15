import uuid
from datetime import datetime, timedelta, timezone

import jwt  # PyJWT
from argon2 import PasswordHasher
from argon2.exceptions import InvalidHashError, VerifyMismatchError

from ..config import settings

_hasher = PasswordHasher()


def hash_password(password: str) -> str:
    """Retourne l'empreinte Argon2 (avec sel aléatoire intégré)."""
    return _hasher.hash(password)


def verify_password(password: str, password_hash: str) -> bool:
    """Compare un mot de passe à son empreinte."""
    try:
        return _hasher.verify(password_hash, password)
    except (VerifyMismatchError, InvalidHashError):
        return False


# Empreinte factice : temps de réponse constant même si l'email est inconnu.
DUMMY_HASH = hash_password("mot-de-passe-factice-pour-uniformiser-le-temps")


def create_access_token(user_id: uuid.UUID, role: str) -> str:
    now = datetime.now(timezone.utc)
    payload = {
        "sub": str(user_id),
        "role": role,
        "type": "access",
        "jti": uuid.uuid4().hex,
        "iat": now,
        "exp": now + timedelta(minutes=settings.access_token_expire_minutes),
    }
    return jwt.encode(payload, settings.jwt_secret_key, algorithm=settings.jwt_algorithm)


def decode_access_token(token: str) -> dict:
    payload = jwt.decode(
        token,
        settings.jwt_secret_key,
        algorithms=[settings.jwt_algorithm],
        options={"require": ["exp", "sub", "iat"]},
    )
    if payload.get("type") != "access":
        raise jwt.InvalidTokenError("mauvais type de jeton")
    return payload


def create_temp_mfa_token(user_id: uuid.UUID) -> str:
    """
    Jeton intermédiaire émis après le premier facteur (mot de passe OK)
    quand MFA est activé. Durée courte : 5 minutes.
    Ce jeton ne donne accès à rien — il sert uniquement à valider
    le second facteur sur /auth/mfa/validate.
    """
    now = datetime.now(timezone.utc)
    payload = {
        "sub": str(user_id),
        "type": "mfa_pending",
        "jti": uuid.uuid4().hex,
        "iat": now,
        "exp": now + timedelta(minutes=5),
    }
    return jwt.encode(payload, settings.jwt_secret_key, algorithm=settings.jwt_algorithm)


def decode_temp_mfa_token(token: str) -> dict:
    payload = jwt.decode(
        token,
        settings.jwt_secret_key,
        algorithms=[settings.jwt_algorithm],
        options={"require": ["exp", "sub", "iat"]},
    )
    if payload.get("type") != "mfa_pending":
        raise jwt.InvalidTokenError("mauvais type de jeton MFA")
    return payload


# ---------------------------------------------------------------------------
# Reset mot de passe
# ---------------------------------------------------------------------------

def create_password_reset_token(user_id: uuid.UUID, email: str) -> str:
    """JWT reset valable 30 minutes — usage unique."""
    now = datetime.now(timezone.utc)
    payload = {
        "sub": str(user_id),
        "email": email,
        "type": "password_reset",
        "jti": uuid.uuid4().hex,
        "iat": now,
        "exp": now + timedelta(minutes=30),
    }
    return jwt.encode(payload, settings.jwt_secret_key, algorithm=settings.jwt_algorithm)


def decode_password_reset_token(token: str) -> dict:
    payload = jwt.decode(
        token,
        settings.jwt_secret_key,
        algorithms=[settings.jwt_algorithm],
        options={"require": ["exp", "sub", "iat"]},
    )
    if payload.get("type") != "password_reset":
        raise jwt.InvalidTokenError("mauvais type de jeton reset")
    return payload
