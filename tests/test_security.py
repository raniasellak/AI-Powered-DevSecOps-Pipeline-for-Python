import uuid
from datetime import datetime, timedelta, timezone

import jwt
import pytest

from backend.app.auth.security import (
    create_access_token,
    decode_access_token,
    hash_password,
    verify_password,
)
from backend.app.config import settings


def test_hash_password_ne_stocke_pas_le_mot_de_passe_en_clair():
    h = hash_password("MotDePasseSolide123!")
    assert "MotDePasseSolide123!" not in h
    assert h.startswith("$argon2")


def test_meme_mot_de_passe_donne_deux_empreintes_differentes():
    # Sel aleatoire : deux empreintes differentes
    assert hash_password("abc123abc123") != hash_password("abc123abc123")


def test_verify_password():
    h = hash_password("MotDePasseSolide123!")
    assert verify_password("MotDePasseSolide123!", h)
    assert not verify_password("mauvais-mot-de-passe", h)


def test_verify_password_empreinte_invalide_retourne_false():
    assert not verify_password("x", "pas-une-empreinte-argon2")


def test_access_token_aller_retour():
    user_id = uuid.uuid4()
    payload = decode_access_token(create_access_token(user_id, "freelance"))
    assert payload["sub"] == str(user_id)
    assert payload["role"] == "freelance"
    assert payload["type"] == "access"


def test_jeton_expire_refuse():
    past = datetime.now(timezone.utc) - timedelta(minutes=5)
    token = jwt.encode(
        {"sub": str(uuid.uuid4()), "type": "access", "iat": past, "exp": past},
        settings.jwt_secret_key,
        algorithm="HS256",
    )
    with pytest.raises(jwt.ExpiredSignatureError):
        decode_access_token(token)


def test_jeton_signe_avec_une_autre_cle_refuse():
    now = datetime.now(timezone.utc)
    token = jwt.encode(
        {
            "sub": str(uuid.uuid4()),
            "type": "access",
            "iat": now,
            "exp": now + timedelta(minutes=5),
        },
        "une-autre-cle-de-32-octets-minimum-pour-hs256",
        algorithm="HS256",
    )
    with pytest.raises(jwt.InvalidSignatureError):
        decode_access_token(token)


def test_jeton_alg_none_refuse():
    # Attaque classique : jeton non signe (alg=none)
    token = jwt.encode(
        {"sub": str(uuid.uuid4()), "type": "access"}, key=None, algorithm="none"
    )
    with pytest.raises(jwt.InvalidTokenError):
        decode_access_token(token)


def test_jeton_d_un_autre_type_refuse():
    now = datetime.now(timezone.utc)
    token = jwt.encode(
        {
            "sub": str(uuid.uuid4()),
            "type": "refresh",
            "iat": now,
            "exp": now + timedelta(minutes=5),
        },
        settings.jwt_secret_key,
        algorithm="HS256",
    )
    with pytest.raises(jwt.InvalidTokenError):
        decode_access_token(token)
