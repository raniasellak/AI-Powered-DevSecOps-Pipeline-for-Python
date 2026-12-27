"""Route POST /missions/{id}/pay (P4), avec un faux PayPal.

- seul un membre finance paie, jamais celui qui a recrute (separation des roles)
- on ne paie qu'une mission facturee (P3), au montant de la facture
- double clic = un seul paiement, une seule commande PayPal
"""

import json
import uuid
from datetime import UTC, datetime, timedelta
from decimal import Decimal

import httpx
import pytest

from backend.app.auth.models import Organisation, OrganisationMember, User
from backend.app.auth.security import create_access_token
from backend.app.config import settings
from backend.app.database import SessionLocal
from backend.app.invoices.models import Invoice
from backend.app.invoices.service import create_invoice_for_mission
from backend.app.missions import models as mission_models
from backend.app.organisations.deps import FINANCE, MANAGER
from backend.app.payments import paypal_client
from backend.app.payments.models import PAYMENT_FAILED, Payment


class FakePayPal:
    """Remplace le client PayPal : aucun appel reseau."""

    def __init__(self):
        self.calls = []
        self.down = False
        # etat renvoye pour une commande existante (None = expiree, inconnue)
        self.order_status = None
        self.status_checks = []
        self.captures = []
        self.on_create = None

    def get_order_status(self, *, order_id):
        if self.down:
            raise paypal_client.PayPalError("PayPal injoignable")
        self.status_checks.append(order_id)
        return self.order_status

    def capture_order(self, *, order_id, request_id):
        self.captures.append((order_id, request_id))

    def __call__(self, **kwargs):
        if self.down:
            raise paypal_client.PayPalError("PayPal injoignable")
        self.calls.append(kwargs)
        if self.on_create:
            # simule une autre requete qui agit pendant l'appel a PayPal
            self.on_create()
        return paypal_client.PayPalOrder(
            id=f"ORDER-{len(self.calls)}",
            approve_url=f"https://sandbox.paypal.test/approve/{len(self.calls)}",
        )


@pytest.fixture
def paypal(monkeypatch):
    fake = FakePayPal()
    monkeypatch.setattr(paypal_client, "create_order", fake)
    monkeypatch.setattr(paypal_client, "get_order_status", fake.get_order_status)
    monkeypatch.setattr(paypal_client, "capture_order", fake.capture_order)
    return fake


def _user(db, email, role="entreprise") -> User:
    # Mot de passe inutile ici : on fabrique directement le jeton (tests rapides)
    user = User(email=email, password_hash="non-utilise", role=role)
    db.add(user)
    db.flush()
    return user


def _member(db, user, org, role):
    db.add(OrganisationMember(user_id=user.id, organisation_id=org.id, org_role=role))


@pytest.fixture
def world(client):
    """Entreprise A (manager + 2 finance), entreprise B, un freelance, une mission
    facturee (module P3) et approuvee de 1800.00."""
    with SessionLocal() as db:
        manager = _user(db, "manager@a.com")
        finance = _user(db, "finance@a.com")
        finance2 = _user(db, "finance2@a.com")
        finance_b = _user(db, "finance@b.com")
        freelance = _user(db, "freelance@x.com", "freelance")
        org_a = Organisation(name="A", owner_id=manager.id)
        org_b = Organisation(name="B", owner_id=finance_b.id)
        db.add_all([org_a, org_b])
        db.flush()
        _member(db, manager, org_a, MANAGER)
        _member(db, finance, org_a, FINANCE)
        _member(db, finance2, org_a, FINANCE)
        _member(db, finance_b, org_b, FINANCE)
        mission = mission_models.Mission(
            title="Logo",
            amount=Decimal("1800.00"),
            freelance_id=freelance.id,
            client_id=manager.id,
            confirmed_by_id=manager.id,
            organization_id=org_a.id,
            status=mission_models.MISSION_CONFIRMED,
            payment_approved_by_id=finance.id,
        )
        db.add(mission)
        db.commit()
        # Facture reelle de P3 : la mission passe a "invoiced"
        create_invoice_for_mission(mission.id, db)
        users = {
            "manager": manager,
            "finance": finance,
            "finance2": finance2,
            "finance_b": finance_b,
            "freelance": freelance,
        }
        return {
            "mission": str(mission.id),
            **{
                name: {"Authorization": f"Bearer {create_access_token(u.id, u.role)}"}
                for name, u in users.items()
            },
        }


def _charged(ht: Decimal) -> Decimal:
    """Montant attendu chez PayPal : TTC (TVA 20 %) converti au taux fixe."""
    return (ht * Decimal("1.20") * settings.payment_exchange_rate).quantize(
        Decimal("0.01")
    )


def _pay(client, world, who="finance", **kwargs):
    return client.post(
        f"/missions/{world['mission']}/pay", headers=world[who], **kwargs
    )


def _update_mission(world, **values):
    with SessionLocal() as db:
        mission = db.get(mission_models.Mission, uuid.UUID(world["mission"]))
        for key, value in values.items():
            setattr(mission, key, value)
        if "amount" in values:
            # La facture porte toujours le montant de la mission
            invoice = db.query(Invoice).filter_by(mission_id=mission.id).one()
            invoice.amount = values["amount"]
        db.commit()


# --- Chemin normal -------------------------------------------------------


def test_finance_paie_la_mission(client, world, paypal):
    r = _pay(client, world)
    assert r.status_code == 201, r.text
    body = r.json()
    assert body["status"] == "pending"
    # 1800.00 MAD HT -> 2160.00 MAD TTC -> 200.02 EUR au taux par defaut
    assert Decimal(body["amount"]) == _charged(Decimal("1800.00")) == Decimal("200.02")
    assert body["currency"] == settings.payment_currency
    assert body["approve_url"] == "https://sandbox.paypal.test/approve/1"
    assert paypal.calls[0]["amount"] == Decimal("200.02")
    assert paypal.calls[0]["currency"] == "EUR"


def test_montant_envoye_par_le_navigateur_ignore(client, world, paypal):
    r = _pay(client, world, json={"amount": "1.00", "currency": "USD"})
    assert r.status_code == 201
    assert Decimal(r.json()["amount"]) == _charged(Decimal("1800.00"))
    assert paypal.calls[0]["amount"] == _charged(Decimal("1800.00"))


def test_montant_ttc_converti_en_euros(client, world, paypal):
    # Exemple de la relecture : 750,50 MAD HT = 900,60 MAD TTC sur le PDF
    _update_mission(world, amount=Decimal("750.50"))
    r = _pay(client, world)
    assert r.status_code == 201
    expected = (Decimal("900.60") * settings.payment_exchange_rate).quantize(
        Decimal("0.01")
    )
    assert Decimal(r.json()["amount"]) == expected == Decimal("83.40")
    assert paypal.calls[0]["currency"] == "EUR"


def test_taux_de_change_reglable(client, world, paypal, monkeypatch):
    monkeypatch.setattr(settings, "payment_exchange_rate", Decimal("0.1"))
    assert Decimal(_pay(client, world).json()["amount"]) == Decimal("216.00")


def test_sans_conversion_si_meme_devise(client, world, paypal, monkeypatch):
    monkeypatch.setattr(settings, "payment_currency", "MAD")
    assert Decimal(_pay(client, world).json()["amount"]) == Decimal("2160.00")


def test_double_clic_un_seul_paiement(client, world, paypal):
    first = _pay(client, world)
    second = _pay(client, world)
    assert first.status_code == 201
    assert second.status_code == 200
    assert second.json()["id"] == first.json()["id"]
    assert len(paypal.calls) == 1
    with SessionLocal() as db:
        assert db.query(Payment).count() == 1


# --- Qui peut payer ------------------------------------------------------


def test_sans_jeton_refuse(client, world, paypal):
    r = client.post(f"/missions/{world['mission']}/pay")
    assert r.status_code == 401


@pytest.mark.parametrize(
    "who, code",
    [
        ("manager", 403),  # recruteur : membre mais pas finance
        ("freelance", 404),  # pas membre de l'entreprise
        ("finance_b", 404),  # autre entreprise : rien n'est revele (IDOR)
    ],
)
def test_seule_la_finance_de_l_entreprise_paie(client, world, paypal, who, code):
    assert _pay(client, world, who).status_code == code
    assert paypal.calls == []


def test_finance_qui_a_confirme_ne_paie_pas(client, world, paypal):
    with SessionLocal() as db:
        finance_id = db.query(User).filter_by(email="finance@a.com").one().id
    _update_mission(world, confirmed_by_id=finance_id)
    assert _pay(client, world).status_code == 403


def test_mission_inconnue_404(client, world, paypal):
    r = client.post(f"/missions/{uuid.uuid4()}/pay", headers=world["finance"])
    assert r.status_code == 404


# --- Etat de la mission --------------------------------------------------


def test_mission_non_approuvee_refusee(client, world, paypal):
    _update_mission(world, payment_approved_by_id=None)
    assert _pay(client, world).status_code == 409
    assert paypal.calls == []


def test_mission_non_facturee_refusee(client, world, paypal):
    _update_mission(world, status=mission_models.MISSION_DELIVERED)
    assert _pay(client, world).status_code == 409


def test_mission_confirmee_sans_facture_refusee(client, world, paypal):
    with SessionLocal() as db:
        db.query(Invoice).delete()
        db.commit()
    _update_mission(world, status=mission_models.MISSION_CONFIRMED)
    r = _pay(client, world)
    assert r.status_code == 409
    assert r.json()["detail"] == "La mission doit etre facturee avant paiement."
    assert paypal.calls == []


def test_mission_deja_payee_refusee(client, world, paypal):
    _update_mission(world, status=mission_models.MISSION_PAID)
    assert _pay(client, world).status_code == 409


# --- PayPal en panne -----------------------------------------------------


def test_paypal_en_panne_puis_nouvel_essai(client, world, paypal):
    paypal.down = True
    r = _pay(client, world)
    assert r.status_code == 502
    assert r.json()["detail"] == "Service de paiement indisponible."
    with SessionLocal() as db:
        assert db.query(Payment).one().status == PAYMENT_FAILED

    paypal.down = False
    assert _pay(client, world).status_code == 201


# --- Score de fraude : alerte, jamais de blocage -------------------------


def test_score_de_fraude_eleve_ne_bloque_pas(client, world, paypal):
    # 9500 : juste sous le seuil + premier paiement au freelance = 45
    _update_mission(world, amount=Decimal("9500.00"))
    r = _pay(client, world)
    assert r.status_code == 201
    assert r.json()["fraud_score"] == 45
    assert (
        r.json()["fraud_reasons"] == "juste_sous_le_seuil,premier_paiement_au_freelance"
    )
    assert len(paypal.calls) == 1


# --- Double validation au-dessus du seuil --------------------------------

BIG_AMOUNT = Decimal("10000.00")  # egal au seuil par defaut : deja concerne


# --- Paiement abandonne (PayPal ferme sans valider) ---------------------------


def _age_payment(world, hours=4, **values):
    """Vieillit le paiement en attente de la mission (et change d'autres champs)."""
    with SessionLocal() as db:
        payment = (
            db.query(Payment).filter_by(mission_id=uuid.UUID(world["mission"])).one()
        )
        payment.created_at = datetime.now(UTC) - timedelta(hours=hours)
        for key, value in values.items():
            setattr(payment, key, value)
        db.commit()


def _statuses(world):
    with SessionLocal() as db:
        rows = db.query(Payment).filter_by(mission_id=uuid.UUID(world["mission"]))
        return sorted(p.status for p in rows)


def test_paiement_recent_garde_le_meme_lien(client, world, paypal):
    first = _pay(client, world).json()
    _age_payment(world, hours=2)
    again = _pay(client, world)
    assert again.status_code == 200
    assert again.json()["approve_url"] == first["approve_url"]
    assert paypal.status_checks == []


def test_paiement_abandonne_nouvelle_commande(client, world, paypal):
    first = _pay(client, world).json()
    _age_payment(world)  # plus de 3 h : la commande PayPal a expire
    paypal.order_status = None
    r = _pay(client, world)
    assert r.status_code == 201
    assert r.json()["approve_url"] != first["approve_url"]
    assert len(paypal.calls) == 2
    assert paypal.status_checks == ["ORDER-1"]
    assert _statuses(world) == [PAYMENT_FAILED, "pending"]
    # double clic sur le nouveau paiement : toujours le meme
    assert _pay(client, world).json()["approve_url"] == r.json()["approve_url"]


def test_commande_annulee_chez_paypal_remplacee(client, world, paypal):
    _pay(client, world)
    _age_payment(world)
    paypal.order_status = "VOIDED"
    assert _pay(client, world).status_code == 201
    assert _statuses(world) == [PAYMENT_FAILED, "pending"]


def test_double_clic_pendant_la_creation_aucune_deuxieme_commande(
    client, world, paypal
):
    # 1er clic : paiement enregistre, commande PayPal encore en creation
    _pay(client, world)
    _age_payment(world, hours=0, approve_url=None, paypal_order_id=None)
    r = _pay(client, world)
    assert r.status_code == 409
    assert "en cours de creation" in r.json()["detail"]
    assert len(paypal.calls) == 1  # pas de deuxieme commande
    assert _statuses(world) == ["pending"]


def test_paiement_reste_sans_lien_recree_apres_delai(client, world, paypal):
    _pay(client, world)
    # sans lien depuis 5 minutes : la creation a echoue (serveur arrete...)
    _age_payment(world, hours=5 / 60, approve_url=None, paypal_order_id=None)
    r = _pay(client, world)
    assert r.status_code == 201
    assert paypal.status_checks == []  # aucune commande PayPal a verifier
    assert len(paypal.calls) == 2


def test_paiement_remplace_pendant_sa_creation_lien_non_renvoye(client, world, paypal):
    def autre_requete_remplace():
        with SessionLocal() as db:
            db.query(Payment).filter_by(mission_id=uuid.UUID(world["mission"])).update(
                {"status": PAYMENT_FAILED}
            )
            db.commit()

    paypal.on_create = autre_requete_remplace
    r = _pay(client, world)
    assert r.status_code == 409
    assert "remplace" in r.json()["detail"]
    assert "approve_url" not in r.json()


def test_commande_validee_encaissee_sans_doublon(client, world, paypal):
    payment = _pay(client, world).json()
    _age_payment(world)
    paypal.order_status = "APPROVED"
    r = _pay(client, world)
    assert r.status_code == 409
    assert "encaissement en cours" in r.json()["detail"]
    with SessionLocal() as db:
        key = db.get(Payment, uuid.UUID(payment["id"])).idempotency_key
    assert paypal.captures == [("ORDER-1", f"{key}-capture")]
    assert len(paypal.calls) == 1  # aucune nouvelle commande
    assert _statuses(world) == ["pending"]


def test_commande_deja_encaissee_jamais_recreee(client, world, paypal):
    _pay(client, world)
    _age_payment(world)
    paypal.order_status = "COMPLETED"
    assert _pay(client, world).status_code == 409
    assert paypal.captures == []
    assert len(paypal.calls) == 1
    assert _statuses(world) == ["pending"]


def test_paypal_en_panne_paiement_abandonne_garde(client, world, paypal):
    _pay(client, world)
    _age_payment(world)
    paypal.down = True
    assert _pay(client, world).status_code == 502
    assert _statuses(world) == ["pending"]


def test_lecture_commande_paypal(monkeypatch):
    def handler(request):
        if request.url.path == "/v1/oauth2/token":
            return httpx.Response(200, json={"access_token": "jeton"})
        assert request.method == "GET"
        if request.url.path.endswith("/EXPIREE"):
            return httpx.Response(404, json={})
        return httpx.Response(200, json={"id": "ORDER-1", "status": "APPROVED"})

    _mock_paypal(monkeypatch, handler)
    assert paypal_client.get_order_status(order_id="ORDER-1") == "APPROVED"
    assert paypal_client.get_order_status(order_id="EXPIREE") is None


def _second_approval(client, world, who="finance2"):
    return client.post(
        f"/missions/{world['mission']}/second-approval", headers=world[who]
    )


def test_gros_montant_sans_deuxieme_accord_refuse(client, world, paypal):
    _update_mission(world, amount=BIG_AMOUNT)
    r = _pay(client, world)
    assert r.status_code == 409
    assert "deuxieme accord" in r.json()["detail"]
    assert paypal.calls == []


def test_gros_montant_avec_deuxieme_accord_paye(client, world, paypal):
    _update_mission(world, amount=BIG_AMOUNT)
    r = _second_approval(client, world)
    assert r.status_code == 201, r.text
    assert _pay(client, world).status_code == 201
    assert paypal.calls[0]["amount"] == _charged(BIG_AMOUNT)


def test_meme_personne_ne_donne_pas_les_deux_accords(client, world, paypal):
    _update_mission(world, amount=BIG_AMOUNT)
    # "finance" a deja donne le premier accord
    assert _second_approval(client, world, "finance").status_code == 403
    assert _pay(client, world).status_code == 409


def test_deuxieme_accord_une_seule_fois(client, world, paypal):
    _update_mission(world, amount=BIG_AMOUNT)
    assert _second_approval(client, world).status_code == 201
    assert _second_approval(client, world).status_code == 409


def test_deuxieme_accord_inutile_sous_le_seuil(client, world, paypal):
    assert _second_approval(client, world).status_code == 409


def test_deuxieme_accord_sans_premier_accord_refuse(client, world, paypal):
    _update_mission(world, amount=BIG_AMOUNT, payment_approved_by_id=None)
    assert _second_approval(client, world).status_code == 409


@pytest.mark.parametrize("who, code", [("manager", 403), ("finance_b", 404)])
def test_deuxieme_accord_reserve_a_la_finance(client, world, paypal, who, code):
    _update_mission(world, amount=BIG_AMOUNT)
    assert _second_approval(client, world, who).status_code == code


def test_seuil_reglable(client, world, paypal, monkeypatch):
    monkeypatch.setattr(settings, "payment_double_validation_threshold", Decimal(1000))
    assert _pay(client, world).status_code == 409  # 1800 >= 1000


# --- Client PayPal (requetes HTTP simulees) ------------------------------


def _mock_paypal(monkeypatch, handler):
    real_client = httpx.Client

    def client_with_mock(**kwargs):
        return real_client(transport=httpx.MockTransport(handler), **kwargs)

    monkeypatch.setattr(paypal_client.httpx, "Client", client_with_mock)
    monkeypatch.setattr(settings, "paypal_client_id", "id-de-test")
    monkeypatch.setattr(settings, "paypal_client_secret", "secret-de-test")


def test_client_paypal_envoie_montant_et_cle(monkeypatch):
    seen = {}

    def handler(request):
        if request.url.path == "/v1/oauth2/token":
            return httpx.Response(200, json={"access_token": "jeton"})
        seen["headers"] = request.headers
        seen["body"] = json.loads(request.content)
        return httpx.Response(
            201,
            json={
                "id": "ORDER-42",
                "links": [{"rel": "payer-action", "href": "https://paypal/ok"}],
            },
        )

    _mock_paypal(monkeypatch, handler)
    order = paypal_client.create_order(
        amount=Decimal(1800), currency="EUR", reference="m-1", request_id="cle-1"
    )
    assert order.id == "ORDER-42"
    assert order.approve_url == "https://paypal/ok"
    assert seen["headers"]["PayPal-Request-Id"] == "cle-1"
    unit = seen["body"]["purchase_units"][0]
    assert unit["amount"] == {"currency_code": "EUR", "value": "1800.00"}
    context = seen["body"]["payment_source"]["paypal"]["experience_context"]
    assert context["landing_page"] == "LOGIN"


def test_client_paypal_refuse_sans_identifiants(monkeypatch):
    monkeypatch.setattr(settings, "paypal_client_id", "")
    with pytest.raises(paypal_client.PayPalError):
        paypal_client.create_order(
            amount=Decimal(10), currency="EUR", reference="m", request_id="k"
        )


def test_client_paypal_jeton_refuse(monkeypatch):
    _mock_paypal(monkeypatch, lambda request: httpx.Response(401))
    with pytest.raises(paypal_client.PayPalError):
        paypal_client.create_order(
            amount=Decimal(10), currency="EUR", reference="m", request_id="k"
        )
