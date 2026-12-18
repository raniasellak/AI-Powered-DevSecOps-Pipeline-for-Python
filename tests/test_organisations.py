"""
Tests de sécurité — Organisations & RBAC
Couvre : création, isolation inter-organisations (IDOR R09),
         invitation de membres, rôles, suppression.
"""

from .conftest import PASSWORD

ORG_NAME = "Entreprise Alpha"


def _bearer(token):
    return {"Authorization": f"Bearer {token}"}


def _register(client, email, role="freelance"):
    client.post("/auth/register", json={"email": email, "password": PASSWORD, "role": role})


def _login(client, email):
    r = client.post("/auth/login", data={"username": email, "password": PASSWORD})
    return r.json()["access_token"]


def _create_org(client, token, name=ORG_NAME):
    return client.post("/organisations/", json={"name": name}, headers=_bearer(token))


# ---------------------------------------------------------------------------
# Création
# ---------------------------------------------------------------------------

def test_entreprise_peut_creer_organisation(client):
    _register(client, "owner@ex.com", role="entreprise")
    token = _login(client, "owner@ex.com")
    r = _create_org(client, token)
    assert r.status_code == 201
    body = r.json()
    assert body["name"] == ORG_NAME
    assert "id" in body


def test_freelance_ne_peut_pas_creer_organisation(client):
    _register(client, "freelance@ex.com", role="freelance")
    token = _login(client, "freelance@ex.com")
    r = _create_org(client, token)
    assert r.status_code == 403


def test_nom_en_double_refuse(client):
    _register(client, "owner@ex.com", role="entreprise")
    token = _login(client, "owner@ex.com")
    _create_org(client, token)
    r = _create_org(client, token)
    assert r.status_code == 409


# ---------------------------------------------------------------------------
# Isolation inter-organisations (IDOR R09)
# ---------------------------------------------------------------------------

def test_membre_externe_ne_peut_pas_voir_organisation(client):
    # Owner crée l'org
    _register(client, "owner@ex.com", role="entreprise")
    token_owner = _login(client, "owner@ex.com")
    org_id = _create_org(client, token_owner).json()["id"]

    # Utilisateur extérieur — reçoit 404 (R09 : ne révèle pas l'existence)
    _register(client, "stranger@ex.com", role="entreprise")
    token_stranger = _login(client, "stranger@ex.com")

    r = client.get(f"/organisations/{org_id}", headers=_bearer(token_stranger))
    assert r.status_code == 404


def test_membre_peut_voir_son_organisation(client):
    _register(client, "owner@ex.com", role="entreprise")
    token = _login(client, "owner@ex.com")
    org_id = _create_org(client, token).json()["id"]

    r = client.get(f"/organisations/{org_id}", headers=_bearer(token))
    assert r.status_code == 200


def test_membre_externe_ne_peut_pas_lister_membres(client):
    _register(client, "owner@ex.com", role="entreprise")
    token_owner = _login(client, "owner@ex.com")
    org_id = _create_org(client, token_owner).json()["id"]

    _register(client, "attacker@ex.com", role="freelance")
    token_att = _login(client, "attacker@ex.com")

    # 404 : ne révèle pas l'existence de l'organisation à un non-membre (R09)
    r = client.get(f"/organisations/{org_id}/members", headers=_bearer(token_att))
    assert r.status_code == 404


# ---------------------------------------------------------------------------
# Membres & rôles
# ---------------------------------------------------------------------------

def test_owner_peut_inviter_un_membre(client):
    _register(client, "owner@ex.com", role="entreprise")
    token_owner = _login(client, "owner@ex.com")
    org_id = _create_org(client, token_owner).json()["id"]

    _register(client, "manager@ex.com", role="freelance")
    r = client.post(
        f"/organisations/{org_id}/members",
        json={"email": "manager@ex.com", "org_role": "manager"},
        headers=_bearer(token_owner),
    )
    assert r.status_code == 201
    assert r.json()["org_role"] == "manager"


def test_manager_ne_peut_pas_inviter(client):
    _register(client, "owner@ex.com", role="entreprise")
    token_owner = _login(client, "owner@ex.com")
    org_id = _create_org(client, token_owner).json()["id"]

    _register(client, "manager@ex.com", role="freelance")
    client.post(
        f"/organisations/{org_id}/members",
        json={"email": "manager@ex.com", "org_role": "manager"},
        headers=_bearer(token_owner),
    )
    token_manager = _login(client, "manager@ex.com")

    _register(client, "other@ex.com", role="freelance")
    r = client.post(
        f"/organisations/{org_id}/members",
        json={"email": "other@ex.com", "org_role": "finance"},
        headers=_bearer(token_manager),
    )
    assert r.status_code == 403


def test_invitation_en_double_refuse(client):
    _register(client, "owner@ex.com", role="entreprise")
    token_owner = _login(client, "owner@ex.com")
    org_id = _create_org(client, token_owner).json()["id"]

    _register(client, "member@ex.com", role="freelance")
    client.post(
        f"/organisations/{org_id}/members",
        json={"email": "member@ex.com", "org_role": "manager"},
        headers=_bearer(token_owner),
    )
    r = client.post(
        f"/organisations/{org_id}/members",
        json={"email": "member@ex.com", "org_role": "manager"},
        headers=_bearer(token_owner),
    )
    assert r.status_code == 409


def test_owner_peut_retirer_un_membre(client):
    _register(client, "owner@ex.com", role="entreprise")
    token_owner = _login(client, "owner@ex.com")
    org_id = _create_org(client, token_owner).json()["id"]

    _register(client, "member@ex.com", role="freelance")
    member_id = client.post(
        f"/organisations/{org_id}/members",
        json={"email": "member@ex.com", "org_role": "manager"},
        headers=_bearer(token_owner),
    ).json()["id"]

    r = client.delete(f"/organisations/{org_id}/members/{member_id}", headers=_bearer(token_owner))
    assert r.status_code == 204


def test_owner_ne_peut_pas_se_retirer(client):
    _register(client, "owner@ex.com", role="entreprise")
    token_owner = _login(client, "owner@ex.com")
    org_id = _create_org(client, token_owner).json()["id"]

    # Récupère l'id du membre owner
    members = client.get(f"/organisations/{org_id}/members", headers=_bearer(token_owner)).json()
    owner_member_id = members[0]["id"]

    r = client.delete(f"/organisations/{org_id}/members/{owner_member_id}", headers=_bearer(token_owner))
    assert r.status_code == 400
