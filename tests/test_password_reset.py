"""
Tests — Mot de passe oublié / changement de mot de passe.
Couvre :
  * reset : les refresh tokens déjà émis sont révoqués (401 sur /auth/refresh)
  * reset : le lien ne sert qu'une seule fois (2e appel = 400)
  * reset : un jeton sans empreinte du hash courant est refusé
  * reset : le nouveau mot de passe fonctionne au login
  * change-password : mauvais mot de passe actuel refusé
  * change-password : sessions révoquées + nouvelle paire de jetons valide
  * organisations/mine : vide avant création, rempli après (comptes entreprise)
"""

import uuid

import backend.app.auth.router as auth_router
from .conftest import PASSWORD

NEW_PASSWORD = "NouveauMotDePasse456!"


def _bearer(token):
    return {"Authorization": f"Bearer {token}"}


def _register(client, email="alice@example.com"):
    return client.post("/auth/register", json={"email": email, "password": PASSWORD})


def _login_refresh(client, email="alice@example.com", password=PASSWORD):
    """Login puis retourne (access, refresh)."""
    body = client.post(
        "/auth/login", data={"username": email, "password": password}
    ).json()
    return body["access_token"], body["refresh_token"]


def _forgot_password_capturing_token(client, monkeypatch, email="alice@example.com"):
    """Appelle /auth/forgot-password et capture le token envoyé par email."""
    captured = {}
    monkeypatch.setattr(
        auth_router,
        "send_password_reset_email",
        lambda user_id, to, token: captured.update(token=token),
    )
    r = client.post("/auth/forgot-password", json={"email": email})
    assert r.status_code == 200
    return captured["token"]


def _reset(client, token, new_password=NEW_PASSWORD):
    return client.post(
        "/auth/reset-password",
        json={"token": token, "new_password": new_password},
    )


# ---------------------------------------------------------------------------
# Reset : révocation des sessions
# ---------------------------------------------------------------------------

def test_reset_revoque_les_refresh_tokens_existants(client, register, monkeypatch):
    register()
    _, refresh_before = _login_refresh(client)

    token = _forgot_password_capturing_token(client, monkeypatch)
    assert _reset(client, token).status_code == 200

    # L'ancien refresh token ne sert plus : session coupée.
    r = client.post("/auth/refresh", json={"refresh_token": refresh_before})
    assert r.status_code == 401


def test_reset_puis_login_avec_le_nouveau_mot_de_passe(client, register, monkeypatch):
    register()
    token = _forgot_password_capturing_token(client, monkeypatch)
    assert _reset(client, token).status_code == 200

    # Ancien mot de passe refusé, nouveau accepté
    assert (
        client.post(
            "/auth/login", data={"username": "alice@example.com", "password": PASSWORD}
        ).status_code
        == 401
    )
    assert (
        client.post(
            "/auth/login",
            data={"username": "alice@example.com", "password": NEW_PASSWORD},
        ).status_code
        == 200
    )


# ---------------------------------------------------------------------------
# Reset : usage unique du lien
# ---------------------------------------------------------------------------

def test_lien_de_reset_utilise_deux_fois_refuse(client, register, monkeypatch):
    register()
    token = _forgot_password_capturing_token(client, monkeypatch)

    assert _reset(client, token).status_code == 200
    # Deuxième usage du même lien : refusé, le hash a changé.
    assert _reset(client, token).status_code == 400


def test_second_lien_apres_reset_invalide_le_premier(client, register, monkeypatch):
    """Un lien émis avant le reset devient inutilisable après le reset."""
    register()
    old_link = _forgot_password_capturing_token(client, monkeypatch)
    new_link = _forgot_password_capturing_token(client, monkeypatch)

    assert _reset(client, new_link).status_code == 200
    assert _reset(client, old_link).status_code == 400


def test_jeton_reset_sans_empreinte_du_hash_refuse(client, register, monkeypatch):
    """Jeton signé mais sans claim 'pwd' (ancien format) : refusé."""
    import datetime

    import jwt

    from backend.app.config import settings

    r = register()
    user_id = r.json()["id"]
    now = datetime.datetime.now(datetime.timezone.utc)
    forged = jwt.encode(
        {
            "sub": user_id,
            "email": "alice@example.com",
            "type": "password_reset",
            "jti": uuid.uuid4().hex,
            "iat": now,
            "exp": now + datetime.timedelta(minutes=30),
        },
        settings.jwt_secret_key,
        algorithm="HS256",
    )
    assert _reset(client, forged).status_code == 400


def test_forgot_password_email_inconnu_repond_200(client):
    """Anti-énumération : même réponse pour un email absent."""
    r = client.post("/auth/forgot-password", json={"email": "inconnu@example.com"})
    assert r.status_code == 200


# ---------------------------------------------------------------------------
# Change password (utilisateur connecté)
# ---------------------------------------------------------------------------

def test_change_password_mauvais_mot_de_passe_actuel_refuse(client, register):
    register()
    access, _ = _login_refresh(client)
    r = client.post(
        "/auth/change-password",
        headers=_bearer(access),
        json={"current_password": "mauvais-mot-de-passe", "new_password": NEW_PASSWORD},
    )
    assert r.status_code == 401


def test_change_password_revoque_sessions_et_retourne_nouveaux_jetons(
    client, register
):
    register()
    access, refresh_before = _login_refresh(client)

    r = client.post(
        "/auth/change-password",
        headers=_bearer(access),
        json={"current_password": PASSWORD, "new_password": NEW_PASSWORD},
    )
    assert r.status_code == 200
    body = r.json()
    assert body["access_token"] and body["refresh_token"]

    # Les jetons d'avant le changement sont morts.
    assert (
        client.post("/auth/refresh", json={"refresh_token": refresh_before}).status_code
        == 401
    )
    # La nouvelle paire est immédiatement utilisable.
    assert (
        client.post("/auth/refresh", json={"refresh_token": body["refresh_token"]}).status_code
        == 200
    )
    # Le login utilise le nouveau mot de passe.
    assert (
        client.post(
            "/auth/login",
            data={"username": "alice@example.com", "password": NEW_PASSWORD},
        ).status_code
        == 200
    )


# ---------------------------------------------------------------------------
# Organisations /mine (écran « Créer mon entreprise »)
# ---------------------------------------------------------------------------

def test_mine_vide_puis_remplie_apres_creation(client, register):
    register(role="entreprise")
    access, _ = _login_refresh(client)

    # Aucune organisation au départ : l'app affichera « Créer mon entreprise »
    assert client.get("/organisations/mine", headers=_bearer(access)).json() == []

    created = client.post(
        "/organisations/", headers=_bearer(access), json={"name": "ACME SARL"}
    )
    assert created.status_code == 201
    org_id = created.json()["id"]

    mine = client.get("/organisations/mine", headers=_bearer(access)).json()
    assert [o["id"] for o in mine] == [org_id]


def test_mine_refuse_sans_authentification(client):
    assert client.get("/organisations/mine").status_code == 401
