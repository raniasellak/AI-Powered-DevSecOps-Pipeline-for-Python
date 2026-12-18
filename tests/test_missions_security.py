"""Tests de securite du module missions (P2).

- IDOR entre organisations (R09) : une entreprise B ne voit ni ne modifie
  rien de l'entreprise A, et recoit 404 (pas 403) pour ne rien reveler.
- Separation des roles : un recruteur ne peut pas approuver un paiement.
- Integrite : montant fige, une seule mission par offre, avis apres paiement.
"""

import uuid

import pytest

from backend.app.database import SessionLocal
from backend.app.missions.models import Mission

from .conftest import PASSWORD


def _auth(token):
    return {"Authorization": f"Bearer {token}"}


@pytest.fixture
def user(client):
    """Cree un compte et renvoie les en-tetes d'authentification."""

    def _user(email, role="freelance"):
        r = client.post(
            "/auth/register",
            json={"email": email, "password": PASSWORD, "role": role},
        )
        assert r.status_code == 201, r.text
        r = client.post("/auth/login", data={"username": email, "password": PASSWORD})
        assert r.status_code == 200, r.text
        return _auth(r.json()["access_token"])

    return _user


@pytest.fixture
def world(client, user):
    """Deux entreprises A et B, deux freelances, une offre publiee de A."""
    w = {
        "a_owner": user("owner@a.com", "entreprise"),
        "a_manager": user("manager@a.com", "entreprise"),
        "a_finance": user("finance@a.com", "entreprise"),
        "b_owner": user("owner@b.com", "entreprise"),
        "freelance": user("freelance@x.com"),
        "other_freelance": user("autre@x.com"),
    }

    r = client.post(
        "/organisations/", json={"name": "Entreprise A"}, headers=w["a_owner"]
    )
    assert r.status_code == 201
    w["org_a"] = r.json()["id"]
    r = client.post(
        "/organisations/", json={"name": "Entreprise B"}, headers=w["b_owner"]
    )
    w["org_b"] = r.json()["id"]

    for email, role in (("manager@a.com", "manager"), ("finance@a.com", "finance")):
        r = client.post(
            f"/organisations/{w['org_a']}/members",
            json={"email": email, "org_role": role},
            headers=w["a_owner"],
        )
        assert r.status_code == 201, r.text

    r = client.post(
        "/offers",
        json={
            "organization_id": w["org_a"],
            "title": "Logo et charte graphique",
            "description": "Creation d'un logo et de la charte complete.",
            "budget": "2000.00",
            "delivery_days": 10,
        },
        headers=w["a_manager"],
    )
    assert r.status_code == 201, r.text
    w["offer"] = r.json()["id"]
    assert (
        client.post(f"/offers/{w['offer']}/publish", headers=w["a_manager"]).status_code
        == 200
    )
    return w


def _apply(client, world, headers=None, amount="1800.00"):
    return client.post(
        f"/offers/{world['offer']}/applications",
        json={
            "message": "Je peux livrer en 8 jours.",
            "proposed_amount": amount,
            "delivery_days": 8,
        },
        headers=headers or world["freelance"],
    )


@pytest.fixture
def mission(client, world):
    """Candidature acceptee -> mission creee."""
    application = _apply(client, world).json()
    world["application"] = application["id"]
    r = client.post(
        f"/applications/{application['id']}/accept", headers=world["a_manager"]
    )
    assert r.status_code == 201, r.text
    return r.json()


def _set_mission_status(mission_id, status):
    with SessionLocal() as db:
        db.get(Mission, uuid.UUID(mission_id)).status = status
        db.commit()


# --- IDOR entre organisations (R09) --------------------------------------


def test_brouillon_d_une_autre_organisation_introuvable(client, world):
    r = client.post(
        "/offers",
        json={
            "organization_id": world["org_a"],
            "title": "Offre interne",
            "description": "Brouillon visible seulement par A.",
            "budget": "500",
            "delivery_days": 5,
        },
        headers=world["a_owner"],
    )
    draft = r.json()["id"]
    assert client.get(f"/offers/{draft}", headers=world["b_owner"]).status_code == 404
    assert client.get(f"/offers/{draft}", headers=world["freelance"]).status_code == 404
    assert client.get(f"/offers/{draft}", headers=world["a_finance"]).status_code == 200


def test_b_ne_peut_pas_modifier_l_offre_de_a(client, world):
    r = client.patch(
        f"/offers/{world['offer']}", json={"budget": "1"}, headers=world["b_owner"]
    )
    assert r.status_code == 404
    r = client.delete(f"/offers/{world['offer']}", headers=world["b_owner"])
    assert r.status_code == 404


def test_b_ne_peut_pas_publier_pour_a(client, world):
    r = client.post(
        "/offers",
        json={
            "organization_id": world["org_a"],
            "title": "Fausse offre",
            "description": "B tente de publier au nom de A.",
            "budget": "100",
            "delivery_days": 3,
        },
        headers=world["b_owner"],
    )
    assert r.status_code == 404


def test_b_ne_voit_pas_les_offres_internes_de_a(client, world):
    r = client.get(f"/organisations/{world['org_a']}/offers", headers=world["b_owner"])
    assert r.status_code == 404


def test_b_ne_voit_pas_les_candidatures_de_a(client, world):
    _apply(client, world)
    r = client.get(f"/offers/{world['offer']}/applications", headers=world["b_owner"])
    assert r.status_code == 404


def test_b_ne_peut_pas_accepter_une_candidature_de_a(client, world):
    application = _apply(client, world).json()
    r = client.post(
        f"/applications/{application['id']}/accept", headers=world["b_owner"]
    )
    assert r.status_code == 404
    r = client.post(
        f"/applications/{application['id']}/reject", headers=world["b_owner"]
    )
    assert r.status_code == 404


def test_b_ne_voit_pas_la_mission_de_a(client, world, mission):
    assert (
        client.get(f"/missions/{mission['id']}", headers=world["b_owner"]).status_code
        == 404
    )
    assert client.get("/missions", headers=world["b_owner"]).json() == []


def test_un_autre_freelance_ne_voit_pas_la_mission(client, world, mission):
    headers = world["other_freelance"]
    assert client.get(f"/missions/{mission['id']}", headers=headers).status_code == 404
    r = client.post(f"/missions/{mission['id']}/deliver", headers=headers)
    assert r.status_code == 404
    assert client.get("/missions", headers=headers).json() == []


def test_b_ne_peut_pas_confirmer_la_mission_de_a(client, world, mission):
    client.post(f"/missions/{mission['id']}/deliver", headers=world["freelance"])
    r = client.post(f"/missions/{mission['id']}/confirm", headers=world["b_owner"])
    assert r.status_code == 404


def test_b_ne_peut_pas_ajouter_de_membre_chez_a(client, world):
    r = client.post(
        f"/organisations/{world['org_a']}/members",
        json={"email": "owner@b.com", "org_role": "finance"},
        headers=world["b_owner"],
    )
    # Refuse ; le module organisations (P1) repond 403 a un non-membre
    assert r.status_code in (403, 404)
    members = client.get(
        f"/organisations/{world['org_a']}/members", headers=world["a_owner"]
    ).json()
    assert len(members) == 3  # owner, manager, finance : B n'a pas ete ajoute


def test_identifiant_inexistant_et_identifiant_d_autrui_meme_reponse(
    client, world, mission
):
    # Aucune difference entre "n'existe pas" et "appartient a A" (anti-enumeration)
    unknown = client.get(f"/missions/{uuid.uuid4()}", headers=world["b_owner"])
    foreign = client.get(f"/missions/{mission['id']}", headers=world["b_owner"])
    assert unknown.status_code == foreign.status_code == 404
    assert unknown.json() == foreign.json()


# --- Separation des roles ------------------------------------------------


def _confirmed(client, world, mission):
    client.post(f"/missions/{mission['id']}/deliver", headers=world["freelance"])
    r = client.post(f"/missions/{mission['id']}/confirm", headers=world["a_manager"])
    assert r.status_code == 200, r.text


def test_recruteur_ne_peut_pas_approuver_le_paiement(client, world, mission):
    _confirmed(client, world, mission)
    url = f"/missions/{mission['id']}/approve-payment"
    assert client.post(url, headers=world["a_manager"]).status_code == 403
    assert client.post(url, headers=world["a_owner"]).status_code == 403
    assert client.post(url, headers=world["freelance"]).status_code == 404


def test_finance_approuve_le_paiement(client, world, mission):
    _confirmed(client, world, mission)
    url = f"/missions/{mission['id']}/approve-payment"
    r = client.post(url, headers=world["a_finance"])
    assert r.status_code == 200
    assert r.json()["payment_approved_by_id"] is not None
    # Pas de deuxieme approbation
    assert client.post(url, headers=world["a_finance"]).status_code == 409


def test_approbation_impossible_avant_confirmation(client, world, mission):
    r = client.post(
        f"/missions/{mission['id']}/approve-payment", headers=world["a_finance"]
    )
    assert r.status_code == 409


def test_finance_ne_peut_ni_recruter_ni_confirmer(client, world, mission):
    application = _apply(client, world, headers=world["other_freelance"])
    assert application.status_code == 404  # offre attribuee : plus ouverte
    client.post(f"/missions/{mission['id']}/deliver", headers=world["freelance"])
    r = client.post(f"/missions/{mission['id']}/confirm", headers=world["a_finance"])
    assert r.status_code == 403
    r = client.post(
        "/offers",
        json={
            "organization_id": world["org_a"],
            "title": "Offre par la finance",
            "description": "La finance ne publie pas d'offre.",
            "budget": "100",
            "delivery_days": 3,
        },
        headers=world["a_finance"],
    )
    assert r.status_code == 403


def test_seul_le_freelance_de_la_mission_la_livre(client, world, mission):
    r = client.post(f"/missions/{mission['id']}/deliver", headers=world["a_manager"])
    assert r.status_code == 403


def test_une_entreprise_ne_peut_pas_postuler(client, world):
    assert _apply(client, world, headers=world["b_owner"]).status_code == 403


def test_owner_non_attribuable(client, world):
    r = client.post(
        f"/organisations/{world['org_a']}/members",
        json={"email": "owner@b.com", "org_role": "owner"},
        headers=world["a_owner"],
    )
    assert r.status_code == 422


# --- Integrite des offres et missions -----------------------------------


def test_montant_de_la_mission_fige(client, world, mission):
    assert mission["amount"] == "1800.00"
    assert mission["status"] == "pending"
    # Aucune route ne modifie une mission directement
    r = client.patch(
        f"/missions/{mission['id']}", json={"amount": "99999"}, headers=world["a_owner"]
    )
    assert r.status_code == 405
    # L'offre attribuee n'est plus modifiable
    r = client.patch(
        f"/offers/{world['offer']}", json={"budget": "99999"}, headers=world["a_owner"]
    )
    assert r.status_code == 409
    r = client.get(f"/missions/{mission['id']}", headers=world["freelance"])
    assert r.json()["amount"] == "1800.00"


def test_champs_non_prevus_refuses(client, world):
    r = client.post(
        "/offers",
        json={
            "organization_id": world["org_a"],
            "title": "Offre deja publiee",
            "description": "Tentative d'injecter le statut.",
            "budget": "100",
            "delivery_days": 3,
            "status": "assigned",
        },
        headers=world["a_owner"],
    )
    assert r.status_code == 422


@pytest.mark.parametrize("amount", ["0", "-50", "12.345", "100000000000"])
def test_montant_invalide_refuse(client, world, amount):
    assert _apply(client, world, amount=amount).status_code == 422


def test_une_seule_mission_par_offre(client, world, mission):
    r = client.post(
        f"/applications/{world['application']}/accept", headers=world["a_manager"]
    )
    assert r.status_code == 409
    missions = client.get("/missions", headers=world["a_owner"]).json()
    assert len(missions) == 1


def test_accepter_rejette_les_autres_candidatures(client, world):
    first = _apply(client, world).json()
    second = _apply(client, world, headers=world["other_freelance"]).json()
    client.post(f"/applications/{first['id']}/accept", headers=world["a_manager"])
    mine = client.get("/applications/me", headers=world["other_freelance"]).json()
    assert [a["status"] for a in mine if a["id"] == second["id"]] == ["rejected"]


def test_candidature_en_double_refusee(client, world):
    assert _apply(client, world).status_code == 201
    assert _apply(client, world).status_code == 409


def test_pas_de_candidature_sur_un_brouillon(client, world):
    r = client.post(
        "/offers",
        json={
            "organization_id": world["org_a"],
            "title": "Brouillon",
            "description": "Offre pas encore publiee.",
            "budget": "300",
            "delivery_days": 4,
        },
        headers=world["a_owner"],
    )
    draft = r.json()["id"]
    r = client.post(
        f"/offers/{draft}/applications",
        json={
            "message": "Je postule quand meme.",
            "proposed_amount": "300",
            "delivery_days": 4,
        },
        headers=world["freelance"],
    )
    assert r.status_code == 404
    public = client.get("/offers", headers=world["freelance"]).json()
    assert draft not in [o["id"] for o in public]


# --- Avis reserves aux missions payees ---------------------------------


def test_avis_refuse_avant_paiement(client, world, mission):
    _confirmed(client, world, mission)
    r = client.post(
        f"/missions/{mission['id']}/review",
        json={"rating": 5, "comment": "Parfait"},
        headers=world["a_manager"],
    )
    assert r.status_code == 409


def test_avis_accepte_apres_paiement_une_seule_fois(client, world, mission):
    _set_mission_status(mission["id"], "paid")
    url = f"/missions/{mission['id']}/review"
    r = client.post(url, json={"rating": 4}, headers=world["a_manager"])
    assert r.status_code == 201
    assert (
        client.post(url, json={"rating": 1}, headers=world["a_owner"]).status_code
        == 409
    )


def test_avis_reserve_a_l_entreprise_de_la_mission(client, world, mission):
    _set_mission_status(mission["id"], "paid")
    url = f"/missions/{mission['id']}/review"
    assert (
        client.post(url, json={"rating": 1}, headers=world["b_owner"]).status_code
        == 404
    )
    assert (
        client.post(url, json={"rating": 5}, headers=world["freelance"]).status_code
        == 404
    )
