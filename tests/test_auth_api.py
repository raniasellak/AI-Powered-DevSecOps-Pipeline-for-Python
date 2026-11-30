from .conftest import PASSWORD


def _bearer(token):
    return {"Authorization": f"Bearer {token}"}


def test_health(client):
    assert client.get("/health").json() == {"status": "ok"}


# --- Inscription ---------------------------------------------------------


def test_inscription_ok(register):
    r = register()
    assert r.status_code == 201
    body = r.json()
    assert body["email"] == "alice@example.com"
    assert body["role"] == "freelance"
    # L'empreinte du mot de passe ne sort jamais de l'API
    assert "password" not in body and "password_hash" not in body


def test_email_en_double_refuse_meme_avec_majuscules(register):
    assert register().status_code == 201
    assert register(email="ALICE@example.com").status_code == 409


def test_mot_de_passe_trop_court_refuse(register):
    assert register(password="court").status_code == 422


def test_role_admin_impossible_a_l_inscription(register):
    assert register(role="admin").status_code == 422


# --- Connexion -----------------------------------------------------------


def test_connexion_ok(register, login):
    register()
    r = login()
    assert r.status_code == 200
    body = r.json()
    assert body["token_type"] == "bearer"
    assert body["access_token"] and body["refresh_token"]


def test_mauvais_mot_de_passe_et_email_inconnu_meme_message(register, login):
    # Meme reponse dans les deux cas : on ne revele pas si le compte existe
    register()
    wrong_password = login(password="mauvais-mot-de-passe")
    unknown_email = login(email="inconnu@example.com", password=PASSWORD)
    assert wrong_password.status_code == unknown_email.status_code == 401
    assert wrong_password.json() == unknown_email.json()


# --- Routes protegees ----------------------------------------------------


def test_me_sans_jeton_refuse(client):
    assert client.get("/auth/me").status_code == 401


def test_me_avec_jeton(client, register, login):
    register()
    token = login().json()["access_token"]
    r = client.get("/auth/me", headers=_bearer(token))
    assert r.status_code == 200
    assert r.json()["email"] == "alice@example.com"


def test_me_jeton_falsifie_refuse(client):
    assert client.get("/auth/me", headers=_bearer("abc.def.ghi")).status_code == 401


def test_route_admin_refusee_a_un_freelance(client, register, login):
    register()
    token = login().json()["access_token"]
    assert client.get("/auth/admin/ping", headers=_bearer(token)).status_code == 403


# --- Refresh token -------------------------------------------------------


def test_refresh_donne_un_nouveau_jeton(client, register, login):
    register()
    old = login().json()["refresh_token"]
    r = client.post("/auth/refresh", json={"refresh_token": old})
    assert r.status_code == 200
    assert r.json()["refresh_token"] != old


def test_rejeu_d_un_refresh_token_revoque_toute_la_famille(client, register, login):
    register()
    first = login().json()["refresh_token"]
    second = client.post("/auth/refresh", json={"refresh_token": first}).json()[
        "refresh_token"
    ]

    # Un attaquant rejoue l'ancien jeton : refuse...
    assert client.post("/auth/refresh", json={"refresh_token": first}).status_code == 401
    # ...et le jeton legitime le plus recent est revoque aussi
    assert client.post("/auth/refresh", json={"refresh_token": second}).status_code == 401


def test_logout_revoque_le_refresh_token(client, register, login):
    register()
    token = login().json()["refresh_token"]
    assert client.post("/auth/logout", json={"refresh_token": token}).status_code == 204
    assert client.post("/auth/refresh", json={"refresh_token": token}).status_code == 401
