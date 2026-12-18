"""
Tests de sécurité — MFA TOTP
Couvre : setup, confirm, login avec second facteur, désactivation,
         code invalide, token intermédiaire expiré.
"""

import pyotp

from .conftest import PASSWORD


def _bearer(token):
    return {"Authorization": f"Bearer {token}"}


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

def _register_and_login(client, email="mfa_user@example.com"):
    client.post("/auth/register", json={"email": email, "password": PASSWORD})
    r = client.post("/auth/login", data={"username": email, "password": PASSWORD})
    return r.json()["access_token"]


def _setup_mfa(client, token):
    """Déclenche le setup MFA et retourne le secret."""
    r = client.post("/auth/mfa/setup", headers=_bearer(token))
    assert r.status_code == 200, r.text
    return r.json()["secret"]


def _valid_code(secret):
    return pyotp.TOTP(secret).now()


# ---------------------------------------------------------------------------
# Tests setup / confirm
# ---------------------------------------------------------------------------

def test_mfa_setup_retourne_uri_et_secret(client):
    token = _register_and_login(client)
    r = client.post("/auth/mfa/setup", headers=_bearer(token))
    assert r.status_code == 200
    body = r.json()
    assert "provisioning_uri" in body
    assert "otpauth://totp/" in body["provisioning_uri"]
    assert "secret" in body
    assert len(body["secret"]) >= 16


def test_mfa_confirm_avec_code_valide(client):
    token = _register_and_login(client)
    secret = _setup_mfa(client, token)
    r = client.post("/auth/mfa/confirm", json={"code": _valid_code(secret)}, headers=_bearer(token))
    assert r.status_code == 204


def test_mfa_confirm_code_invalide_refuse(client):
    token = _register_and_login(client)
    _setup_mfa(client, token)
    r = client.post("/auth/mfa/confirm", json={"code": "000000"}, headers=_bearer(token))
    assert r.status_code == 401


def test_mfa_double_activation_refuse(client):
    token = _register_and_login(client)
    secret = _setup_mfa(client, token)
    client.post("/auth/mfa/confirm", json={"code": _valid_code(secret)}, headers=_bearer(token))
    # Deuxième setup après activation → 409
    r = client.post("/auth/mfa/setup", headers=_bearer(token))
    assert r.status_code == 409


def test_mfa_confirm_sans_setup_refuse(client):
    token = _register_and_login(client)
    r = client.post("/auth/mfa/confirm", json={"code": "123456"}, headers=_bearer(token))
    assert r.status_code == 400


# ---------------------------------------------------------------------------
# Tests login avec MFA activé
# ---------------------------------------------------------------------------

def test_login_avec_mfa_retourne_mfa_required(client):
    token = _register_and_login(client)
    secret = _setup_mfa(client, token)
    client.post("/auth/mfa/confirm", json={"code": _valid_code(secret)}, headers=_bearer(token))

    r = client.post("/auth/login", data={"username": "mfa_user@example.com", "password": PASSWORD})
    assert r.status_code == 200
    body = r.json()
    assert body["mfa_required"] is True
    # Le refresh_token est vide tant que le second facteur n'est pas validé
    assert body["refresh_token"] == ""


def test_login_mfa_second_facteur_valide(client):
    token = _register_and_login(client)
    secret = _setup_mfa(client, token)
    client.post("/auth/mfa/confirm", json={"code": _valid_code(secret)}, headers=_bearer(token))

    r = client.post("/auth/login", data={"username": "mfa_user@example.com", "password": PASSWORD})
    temp_token = r.json()["access_token"]

    r2 = client.post("/auth/mfa/validate", json={"temp_token": temp_token, "code": _valid_code(secret)})
    assert r2.status_code == 200
    body = r2.json()
    assert body["access_token"] != ""
    assert body["refresh_token"] != ""
    assert body["mfa_required"] is False


def test_login_mfa_code_invalide_refuse(client):
    token = _register_and_login(client)
    secret = _setup_mfa(client, token)
    client.post("/auth/mfa/confirm", json={"code": _valid_code(secret)}, headers=_bearer(token))

    r = client.post("/auth/login", data={"username": "mfa_user@example.com", "password": PASSWORD})
    temp_token = r.json()["access_token"]

    r2 = client.post("/auth/mfa/validate", json={"temp_token": temp_token, "code": "000000"})
    assert r2.status_code == 401


def test_mfa_validate_token_falsifie_refuse(client):
    r = client.post("/auth/mfa/validate", json={"temp_token": "faux.token.ici", "code": "123456"})
    assert r.status_code == 401


# ---------------------------------------------------------------------------
# Tests désactivation MFA
# ---------------------------------------------------------------------------

def test_mfa_disable_avec_code_valide(client):
    token = _register_and_login(client)
    secret = _setup_mfa(client, token)
    client.post("/auth/mfa/confirm", json={"code": _valid_code(secret)}, headers=_bearer(token))

    r = client.request("DELETE", "/auth/mfa/disable",
                       json={"code": _valid_code(secret)}, headers=_bearer(token))
    assert r.status_code == 204

    # Après désactivation : login direct sans second facteur
    r2 = client.post("/auth/login", data={"username": "mfa_user@example.com", "password": PASSWORD})
    assert r2.json()["mfa_required"] is False
    assert r2.json()["access_token"] != ""


def test_mfa_disable_code_invalide_refuse(client):
    token = _register_and_login(client)
    secret = _setup_mfa(client, token)
    client.post("/auth/mfa/confirm", json={"code": _valid_code(secret)}, headers=_bearer(token))

    r = client.request("DELETE", "/auth/mfa/disable",
                       json={"code": "000000"}, headers=_bearer(token))
    assert r.status_code == 401
