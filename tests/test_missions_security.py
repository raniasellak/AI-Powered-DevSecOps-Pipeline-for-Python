"""Tests de securite du module missions (P2).

- IDOR entre organisations (R09) : une entreprise B ne voit ni ne modifie
  rien de l'entreprise A, et recoit 404 (pas 403) pour ne rien reveler.
- Separation des roles : un recruteur ne peut pas approuver un paiement.
- Integrite : montant fige, une seule mission par offre, avis apres paiement.
- Abus (R15) : listes paginees et plafonnees ; filtres sans SQL concatene.
- Non-repudiation (M06) : chaque transition est tracee dans le journal
  d'audit chaine, avec son auteur ; une action refusee ne laisse aucune trace.
"""

import uuid
from datetime import date, timedelta

import pytest

from backend.app.database import SessionLocal
from backend.app.invoices.models import AuditLog
from backend.app.invoices.service import verify_audit_chain
from backend.app.missions.models import Mission, Offer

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
    # Tracabilite (M06) : l'approbation est horodatee
    assert r.json()["payment_approved_at"] is not None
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


# --- Pagination, filtres, expiration (R15, ES-08, EF-08, EF-09) ----------


def _offer(client, world, title, budget="1000.00", category=None, deadline=None):
    payload = {
        "organization_id": world["org_a"],
        "title": title,
        "description": "Description suffisamment longue.",
        "budget": budget,
        "delivery_days": 5,
    }
    if category:
        payload["category"] = category
    if deadline:
        payload["application_deadline"] = deadline
    r = client.post("/offers", json=payload, headers=world["a_manager"])
    assert r.status_code == 201, r.text
    offer_id = r.json()["id"]
    r = client.post(f"/offers/{offer_id}/publish", headers=world["a_manager"])
    assert r.status_code == 200, r.text
    return offer_id


@pytest.mark.parametrize(
    "url",
    [
        "/offers",
        "/missions",
        "/applications/me",
    ],
)
@pytest.mark.parametrize("params", ["limit=0", "limit=101", "offset=-1", "offset=10001"])
def test_pagination_hors_bornes_refusee(client, world, url, params):
    r = client.get(f"{url}?{params}", headers=world["freelance"])
    assert r.status_code == 422


def test_pagination_plafonnee_sur_les_listes_d_organisation(client, world):
    for url in (
        f"/organisations/{world['org_a']}/offers",
        f"/offers/{world['offer']}/applications",
    ):
        r = client.get(f"{url}?limit=1000", headers=world["a_manager"])
        assert r.status_code == 422


def test_pagination_decoupe_la_liste_sans_doublon(client, world):
    for i in range(4):
        _offer(client, world, f"Offre numero {i}")
    page1 = client.get("/offers?limit=3", headers=world["freelance"]).json()
    page2 = client.get("/offers?limit=3&offset=3", headers=world["freelance"]).json()
    assert len(page1) == 3 and len(page2) == 2  # 4 offres + celle du fixture
    ids = [o["id"] for o in page1 + page2]
    assert len(set(ids)) == 5


def test_filtres_des_offres(client, world):
    _offer(client, world, "Site vitrine", budget="5000.00", category="web")
    _offer(client, world, "Affiche 100% bio", budget="300.00", category="design")
    get = lambda q: client.get(f"/offers?{q}", headers=world["freelance"]).json()

    assert [o["title"] for o in get("q=vitrine")] == ["Site vitrine"]
    assert [o["title"] for o in get("category=design")] == ["Affiche 100% bio"]
    assert {o["title"] for o in get("budget_min=1500")} == {
        "Site vitrine",
        "Logo et charte graphique",
    }
    assert [o["title"] for o in get("budget_max=500")] == ["Affiche 100% bio"]


def test_recherche_dans_le_titre_et_la_description_sans_casse(client, world):
    # L'offre du jeu de test : titre "Logo et charte graphique",
    # description "Creation d'un logo et de la charte complete."
    get = lambda q: [
        o["title"]
        for o in client.get("/offers", params={"q": q}, headers=world["freelance"]).json()
    ]
    assert get("LOGO") == ["Logo et charte graphique"]  # casse ignoree
    assert get("complete") == ["Logo et charte graphique"]  # description
    assert get("introuvable") == []


@pytest.mark.parametrize("q", ["%", "_", "' OR '1'='1", "%' --"])
def test_recherche_ne_fait_pas_d_injection(client, world, q):
    # Les caracteres speciaux sont cherches litteralement : aucune offre ne
    # contient ces motifs, la liste doit etre vide (et jamais une erreur 500).
    r = client.get("/offers", params={"q": q}, headers=world["freelance"])
    assert r.status_code == 200
    assert r.json() == []


def test_offre_expiree_masquee_et_affichee_expired(client, world):
    offer_id = _offer(
        client, world, "Offre bientot close", deadline=str(date.today() + timedelta(days=1))
    )
    # La date limite passe (simulee en base)
    with SessionLocal() as db:
        db.get(Offer, uuid.UUID(offer_id)).application_deadline = date.today() - timedelta(
            days=1
        )
        db.commit()

    public = client.get("/offers", headers=world["freelance"]).json()
    assert offer_id not in [o["id"] for o in public]
    r = client.get(f"/offers/{offer_id}", headers=world["a_manager"])
    assert r.json()["status"] == "expired"
    r = _apply(client, {**world, "offer": offer_id})
    assert r.status_code == 409


def test_publication_refusee_si_date_limite_passee(client, world):
    r = client.post(
        "/offers",
        json={
            "organization_id": world["org_a"],
            "title": "Offre trop tardive",
            "description": "Description suffisamment longue.",
            "budget": "100",
            "delivery_days": 3,
            "application_deadline": "2020-01-01",
        },
        headers=world["a_manager"],
    )
    offer_id = r.json()["id"]
    r = client.post(f"/offers/{offer_id}/publish", headers=world["a_manager"])
    assert r.status_code == 409


# --- Journal d'audit chaine (M06, R11) --------------------------------------


def _user_id(client, headers):
    return client.get("/auth/me", headers=headers).json()["id"]


def _audit_trail(resource_id):
    """(action, auteur, detail) des lignes d'une ressource, dans l'ordre."""
    with SessionLocal() as db:
        rows = (
            db.query(AuditLog)
            .filter(AuditLog.resource_id == str(resource_id))
            .order_by(AuditLog.seq)
            .all()
        )
        return [(r.action, str(r.actor_id), r.detail) for r in rows]


def _audit_count():
    with SessionLocal() as db:
        return db.query(AuditLog).count()


def test_cycle_de_vie_trace_dans_le_journal_d_audit(client, world, mission):
    _confirmed(client, world, mission)
    r = client.post(
        f"/missions/{mission['id']}/approve-payment", headers=world["a_finance"]
    )
    assert r.status_code == 200, r.text

    manager = _user_id(client, world["a_manager"])
    assert _audit_trail(mission["id"]) == [
        (
            "mission.created",
            manager,
            f"application={world['application']};amount=1800.00",
        ),
        ("mission.delivered", _user_id(client, world["freelance"]), None),
        ("mission.confirmed", manager, None),
        (
            "mission.payment_approved",
            _user_id(client, world["a_finance"]),
            "amount=1800.00",
        ),
    ]
    # Chaine intacte : une ligne modifiee ou supprimee en base serait detectee
    with SessionLocal() as db:
        assert verify_audit_chain(db)["valid"] is True


def test_refus_de_candidature_trace(client, world):
    application = _apply(client, world).json()
    r = client.post(
        f"/applications/{application['id']}/reject", headers=world["a_manager"]
    )
    assert r.status_code == 200, r.text
    assert _audit_trail(application["id"]) == [
        ("application.rejected", _user_id(client, world["a_manager"]), None)
    ]


def test_action_refusee_ne_laisse_aucune_trace(client, world, mission):
    before = _audit_count()
    url = f"/missions/{mission['id']}"
    # 403 : un recruteur n'approuve pas ; 404 : autre organisation ou autre
    # freelance ; 409 : confirmation avant livraison
    assert client.post(f"{url}/approve-payment", headers=world["a_manager"]).status_code == 403
    assert client.post(f"{url}/confirm", headers=world["b_owner"]).status_code == 404
    assert client.post(f"{url}/confirm", headers=world["a_manager"]).status_code == 409
    assert client.post(f"{url}/deliver", headers=world["other_freelance"]).status_code == 404
    assert _audit_count() == before
