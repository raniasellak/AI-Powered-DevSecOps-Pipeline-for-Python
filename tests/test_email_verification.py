"""
Tests — Vérification email
Couvre : token valide, token expiré, token falsifié, double vérification,
         renvoi d'email, utilisateur déjà vérifié.
"""

import uuid
from datetime import datetime, timedelta, timezone

import jwt
import pytest

from backend.app.config import settings
from backend.app.auth.email import create_email_verify_token, decode_email_verify_token
from .conftest import PASSWORD


def _bearer(token):
    return {"Authorization": f"Bearer {token}"}


def _register(client, email="verify@example.com"):
    return client.post("/auth/register", json={"email": email, "password": PASSWORD})


def _login_token(client, email="verify@example.com"):
    return client.post(
        "/auth/login", data={"username": email, "password": PASSWORD}
    ).json()["access_token"]


# ---------------------------------------------------------------------------
# Helpers token
# ---------------------------------------------------------------------------

def _valid_token(user_id: uuid.UUID, email: str) -> str:
    return create_email_verify_token(user_id, email)


def _expired_token(user_id: uuid.UUID, email: str) -> str:
    past = datetime.now(timezone.utc) - timedelta(hours=2)
    payload = {
        "sub": str(user_id),
        "email": email,
        "type": "email_verify",
        "jti": uuid.uuid4().hex,
        "iat": past,
        "exp": past + timedelta(minutes=1),
    }
    return jwt.encode(payload, settings.jwt_secret_key, algorithm="HS256")


# ---------------------------------------------------------------------------
# Tests unitaires du token
# ---------------------------------------------------------------------------

def test_token_encode_decode_aller_retour():
    uid = uuid.uuid4()
    token = create_email_verify_token(uid, "test@ex.com")
    payload = decode_email_verify_token(token)
    assert payload["sub"] == str(uid)
    assert payload["email"] == "test@ex.com"
    assert payload["type"] == "email_verify"


def test_token_expire_refuse():
    uid = uuid.uuid4()
    token = _expired_token(uid, "test@ex.com")
    with pytest.raises(jwt.ExpiredSignatureError):
        decode_email_verify_token(token)


def test_token_mauvais_type_refuse():
    now = datetime.now(timezone.utc)
    token = jwt.encode(
        {"sub": str(uuid.uuid4()), "type": "access", "iat": now,
         "exp": now + timedelta(minutes=5)},
        settings.jwt_secret_key, algorithm="HS256",
    )
    with pytest.raises(jwt.InvalidTokenError):
        decode_email_verify_token(token)


# ---------------------------------------------------------------------------
# Tests API
# ---------------------------------------------------------------------------

def test_inscription_cree_utilisateur_non_verifie(client):
    r = _register(client)
    assert r.status_code == 201
    assert r.json()["is_email_verified"] is False


def test_verify_email_token_valide(client):
    r = _register(client)
    user_id = uuid.UUID(r.json()["id"])
    token = _valid_token(user_id, "verify@example.com")

    r2 = client.get(f"/auth/verify-email?token={token}")
    assert r2.status_code == 200
    assert "succès" in r2.json()["message"]


def test_verify_email_marque_utilisateur_verifie(client):
    r = _register(client)
    user_id = uuid.UUID(r.json()["id"])
    token = _valid_token(user_id, "verify@example.com")
    client.get(f"/auth/verify-email?token={token}")

    # /auth/me doit refléter is_email_verified = True
    access = _login_token(client)
    me = client.get("/auth/me", headers=_bearer(access)).json()
    assert me["is_email_verified"] is True


def test_verify_email_token_expire_refuse(client):
    r = _register(client)
    user_id = uuid.UUID(r.json()["id"])
    token = _expired_token(user_id, "verify@example.com")

    r2 = client.get(f"/auth/verify-email?token={token}")
    assert r2.status_code == 400


def test_verify_email_token_falsifie_refuse(client):
    r2 = client.get("/auth/verify-email?token=faux.token.ici")
    assert r2.status_code == 400


def test_verify_email_double_appel_idempotent(client):
    r = _register(client)
    user_id = uuid.UUID(r.json()["id"])
    token = _valid_token(user_id, "verify@example.com")

    client.get(f"/auth/verify-email?token={token}")
    r2 = client.get(f"/auth/verify-email?token={token}")
    # Deuxième appel : idempotent, pas d'erreur
    assert r2.status_code == 200
    assert "déjà vérifié" in r2.json()["message"]


def test_resend_verification_utilisateur_non_verifie(client):
    _register(client)
    access = _login_token(client)
    r = client.post("/auth/resend-verification", headers=_bearer(access))
    assert r.status_code == 200


def test_resend_verification_utilisateur_deja_verifie(client):
    r = _register(client)
    user_id = uuid.UUID(r.json()["id"])
    token = _valid_token(user_id, "verify@example.com")
    client.get(f"/auth/verify-email?token={token}")

    access = _login_token(client)
    r2 = client.post("/auth/resend-verification", headers=_bearer(access))
    assert r2.status_code == 409


def test_verify_email_mauvais_email_dans_token(client):
    """Token généré pour un autre email → refusé."""
    r = _register(client)
    user_id = uuid.UUID(r.json()["id"])
    # Token avec un email différent de celui de l'utilisateur
    token = create_email_verify_token(user_id, "autre@example.com")
    r2 = client.get(f"/auth/verify-email?token={token}")
    assert r2.status_code == 400
