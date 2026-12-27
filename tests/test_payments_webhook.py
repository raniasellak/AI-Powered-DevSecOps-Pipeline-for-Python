"""Webhook PayPal POST /payments/paypal/webhook (P4), avec un faux PayPal.

- seul un message dont PayPal confirme la signature est traite
- un message trop vieux ou deja recu est ignore (anti-rejeu)
- la mission ne passe a "paid" que si le montant encaisse est le bon, et
  c'est mark_invoice_paid (P3) qui le fait : audit + preuve blockchain
"""

import json
import uuid
from datetime import UTC, datetime, timedelta
from decimal import Decimal

import httpx
import pytest

from backend.app.auth.models import Organisation, User
from backend.app.config import settings
from backend.app.database import SessionLocal
from backend.app.invoices.models import AuditLog, BlockchainProof, Invoice
from backend.app.invoices.service import create_invoice_for_mission
from backend.app.missions import models as mission_models
from backend.app.payments import paypal_client
from backend.app.payments.models import (
    PAYMENT_CAPTURED,
    PAYMENT_FAILED,
    PAYMENT_PENDING,
    Payment,
    WebhookEvent,
)
from tests.test_payments_pay import _mock_paypal

URL = "/payments/paypal/webhook"


class FakePayPal:
    """Remplace verify_webhook et capture_order : aucun appel reseau."""

    def __init__(self):
        self.authentic = True
        self.down = False
        self.verified = []
        self.captures = []

    def verify_webhook(self, *, headers, raw_body):
        if self.down:
            raise paypal_client.PayPalError("PayPal injoignable")
        self.verified.append(raw_body)
        return self.authentic

    def capture_order(self, *, order_id, request_id):
        if self.down:
            raise paypal_client.PayPalError("PayPal injoignable")
        self.captures.append((order_id, request_id))


@pytest.fixture
def paypal(monkeypatch):
    fake = FakePayPal()
    monkeypatch.setattr(paypal_client, "verify_webhook", fake.verify_webhook)
    monkeypatch.setattr(paypal_client, "capture_order", fake.capture_order)
    return fake


@pytest.fixture
def payment(client):
    """Mission facturee de 1800.00 avec un paiement PayPal en attente."""
    with SessionLocal() as db:
        users = [
            User(email=f"{n}@a.com", password_hash="non-utilise", role="entreprise")
            for n in ("manager", "finance", "freelance")
        ]
        db.add_all(users)
        db.flush()
        manager, finance, freelance = users
        org = Organisation(name="A", owner_id=manager.id)
        db.add(org)
        db.flush()
        mission = mission_models.Mission(
            title="Logo",
            amount=Decimal("1800.00"),
            freelance_id=freelance.id,
            client_id=manager.id,
            confirmed_by_id=manager.id,
            organization_id=org.id,
            status=mission_models.MISSION_CONFIRMED,
            payment_approved_by_id=finance.id,
        )
        db.add(mission)
        db.commit()
        create_invoice_for_mission(mission.id, db)
        db.add(
            Payment(
                mission_id=mission.id,
                amount=mission.amount,
                currency="EUR",
                idempotency_key="cle-1",
                paypal_order_id="ORDER-1",
                created_by_id=finance.id,
            )
        )
        db.commit()
        return mission.id


def _headers(sent_at=None):
    sent_at = sent_at or datetime.now(UTC)
    return {
        "PAYPAL-AUTH-ALGO": "SHA256withRSA",
        "PAYPAL-CERT-URL": "https://api.sandbox.paypal.com/v1/notifications/certs/C",
        "PAYPAL-TRANSMISSION-ID": "t-1",
        "PAYPAL-TRANSMISSION-SIG": "signature",
        "PAYPAL-TRANSMISSION-TIME": sent_at.isoformat().replace("+00:00", "Z"),
    }


def _captured(value="1800.00", currency="EUR", order_id="ORDER-1"):
    return {
        "id": f"WH-{uuid.uuid4()}",
        "event_type": "PAYMENT.CAPTURE.COMPLETED",
        "resource": {
            "id": "CAPTURE-1",
            "status": "COMPLETED",
            "amount": {"value": value, "currency_code": currency},
            "supplementary_data": {"related_ids": {"order_id": order_id}},
        },
    }


def _approved(order_id="ORDER-1"):
    return {
        "id": f"WH-{uuid.uuid4()}",
        "event_type": "CHECKOUT.ORDER.APPROVED",
        "resource": {"id": order_id, "status": "APPROVED"},
    }


def _send(client, event, headers=None):
    return client.post(URL, content=json.dumps(event), headers=headers or _headers())


def _state(mission_id):
    with SessionLocal() as db:
        mission = db.get(mission_models.Mission, mission_id)
        payment = db.query(Payment).filter_by(mission_id=mission_id).one()
        return mission, payment


# --- Chemin normal -------------------------------------------------------


def test_payeur_valide_le_serveur_encaisse(client, payment, paypal):
    assert _send(client, _approved()).status_code == 200
    assert paypal.captures == [("ORDER-1", "cle-1-capture")]
    mission, pay = _state(payment)
    # Encaissement demande, mais "paid" seulement a la confirmation
    assert pay.status == PAYMENT_PENDING
    assert mission.status == mission_models.MISSION_INVOICED


def test_capture_confirmee_mission_payee(client, payment, paypal):
    r = _send(client, _captured())
    assert r.status_code == 200, r.text
    mission, pay = _state(payment)
    assert pay.status == PAYMENT_CAPTURED
    assert pay.captured_at is not None
    assert mission.status == mission_models.MISSION_PAID
    assert mission.paid_at is not None
    with SessionLocal() as db:
        # mark_invoice_paid (P3) : preuve blockchain + ligne d'audit
        invoice = db.query(Invoice).filter_by(mission_id=payment).one()
        assert db.query(BlockchainProof).filter_by(invoice_id=invoice.id).count() == 1
        audit = db.query(AuditLog).filter_by(action="invoice.paid").one()
        assert audit.resource_id == str(invoice.id)


def test_capture_sans_accord_finance_jamais_payee(client, payment, paypal, caplog):
    with SessionLocal() as db:
        db.get(mission_models.Mission, payment).payment_approved_by_id = None
        db.commit()
    assert _send(client, _captured()).status_code == 200
    mission, pay = _state(payment)
    # L'argent est encaisse (trace gardee) mais la mission n'est pas "paid"
    assert pay.status == PAYMENT_CAPTURED
    assert mission.status == mission_models.MISSION_INVOICED
    assert "facture non marquee payee" in caplog.text


def test_capture_refusee_paiement_echoue(client, payment, paypal):
    event = _captured()
    event["event_type"] = "PAYMENT.CAPTURE.DENIED"
    assert _send(client, event).status_code == 200
    mission, pay = _state(payment)
    assert pay.status == PAYMENT_FAILED
    assert mission.status == mission_models.MISSION_INVOICED


# --- Authenticite --------------------------------------------------------


def test_signature_refusee_par_paypal(client, payment, paypal):
    paypal.authentic = False
    r = _send(client, _captured())
    assert r.status_code == 400
    assert r.json()["detail"] == "Webhook invalide."
    mission, pay = _state(payment)
    assert pay.status == PAYMENT_PENDING
    assert mission.status == mission_models.MISSION_INVOICED


def test_en_tetes_de_signature_manquants(client, payment, paypal):
    headers = _headers()
    del headers["PAYPAL-TRANSMISSION-SIG"]
    assert _send(client, _captured(), headers).status_code == 400
    assert paypal.verified == []


def test_corps_envoye_a_paypal_sans_modification(client, payment, paypal):
    raw = b'{"id": "WH-1",   "event_type": "AUTRE"}'
    client.post(URL, content=raw, headers=_headers())
    assert paypal.verified == [raw]


def test_webhook_trop_gros_refuse(client, payment, paypal):
    r = client.post(URL, content=b"x" * 70_000, headers=_headers())
    assert r.status_code == 413
    assert paypal.verified == []


# --- Anti-rejeu ----------------------------------------------------------


@pytest.mark.parametrize("delta", [timedelta(minutes=-20), timedelta(minutes=20)])
def test_message_trop_vieux_ou_futur_refuse(client, payment, paypal, delta):
    headers = _headers(datetime.now(UTC) + delta)
    assert _send(client, _captured(), headers).status_code == 400
    assert paypal.verified == []


def test_meme_evenement_traite_une_seule_fois(client, payment, paypal):
    event = _approved()
    assert _send(client, event).json() == {"status": "ok"}
    assert _send(client, event).json() == {"status": "deja traite"}
    assert len(paypal.captures) == 1
    with SessionLocal() as db:
        assert db.query(WebhookEvent).count() == 1


# --- Montant -------------------------------------------------------------


@pytest.mark.parametrize(
    "value, currency", [("1.00", "EUR"), ("1800.00", "USD"), ("abc", "EUR")]
)
def test_montant_ou_devise_incoherent_jamais_paye(
    client, payment, paypal, value, currency
):
    assert _send(client, _captured(value, currency)).status_code == 200
    mission, pay = _state(payment)
    assert pay.status == PAYMENT_FAILED
    assert mission.status == mission_models.MISSION_INVOICED


def test_commande_inconnue_ignoree(client, payment, paypal):
    assert _send(client, _captured(order_id="ORDER-INCONNU")).status_code == 200
    _, pay = _state(payment)
    assert pay.status == PAYMENT_PENDING


# --- PayPal en panne -----------------------------------------------------


def test_paypal_en_panne_puis_renvoi(client, payment, paypal):
    event = _approved()
    paypal.down = True
    assert _send(client, event).status_code == 502
    with SessionLocal() as db:
        # Rien d'enregistre : le renvoi de PayPal sera traite
        assert db.query(WebhookEvent).count() == 0

    paypal.down = False
    assert _send(client, event).json() == {"status": "ok"}
    assert len(paypal.captures) == 1


# --- Client PayPal (requetes HTTP simulees) ------------------------------


def test_client_verification_renvoie_le_corps_exact(monkeypatch):
    seen = {}

    def handler(request):
        if request.url.path == "/v1/oauth2/token":
            return httpx.Response(200, json={"access_token": "jeton"})
        seen["body"] = request.content
        return httpx.Response(200, json={"verification_status": "SUCCESS"})

    _mock_paypal(monkeypatch, handler)
    monkeypatch.setattr(settings, "paypal_webhook_id", "WH-ID-TEST")
    raw = b'{"id":"WH-1","resource":{"amount":{"value":"1800.00"}}}'
    headers = {h.lower(): v for h, v in _headers().items()}
    assert paypal_client.verify_webhook(headers=headers, raw_body=raw) is True
    assert seen["body"].endswith(b'"webhook_event": ' + raw + b"}")
    sent = json.loads(seen["body"])
    assert sent["webhook_id"] == "WH-ID-TEST"
    assert sent["transmission_sig"] == "signature"


def test_client_verification_echec(monkeypatch):
    def handler(request):
        if request.url.path == "/v1/oauth2/token":
            return httpx.Response(200, json={"access_token": "jeton"})
        return httpx.Response(200, json={"verification_status": "FAILURE"})

    _mock_paypal(monkeypatch, handler)
    monkeypatch.setattr(settings, "paypal_webhook_id", "WH-ID-TEST")
    headers = {h.lower(): v for h, v in _headers().items()}
    assert paypal_client.verify_webhook(headers=headers, raw_body=b"{}") is False


def test_client_verification_sans_webhook_id(monkeypatch):
    monkeypatch.setattr(settings, "paypal_webhook_id", "")
    with pytest.raises(paypal_client.PayPalError):
        paypal_client.verify_webhook(headers={}, raw_body=b"{}")


def test_client_capture_avec_cle(monkeypatch):
    seen = {}

    def handler(request):
        if request.url.path == "/v1/oauth2/token":
            return httpx.Response(200, json={"access_token": "jeton"})
        seen["path"] = request.url.path
        seen["key"] = request.headers["PayPal-Request-Id"]
        return httpx.Response(201, json={"id": "ORDER-1", "status": "COMPLETED"})

    _mock_paypal(monkeypatch, handler)
    paypal_client.capture_order(order_id="ORDER-1", request_id="cle-1-capture")
    assert seen == {
        "path": "/v2/checkout/orders/ORDER-1/capture",
        "key": "cle-1-capture",
    }


# --- Paiement remplace (commande abandonnee puis validee quand meme) -----------


def _second_payment(mission_id, first_status, second_status):
    """Le 1er paiement (ORDER-1) a ete remplace par un 2e (ORDER-2)."""
    with SessionLocal() as db:
        first = db.query(Payment).filter_by(mission_id=mission_id).one()
        first.status = first_status
        db.flush()
        db.add(
            Payment(
                mission_id=mission_id,
                amount=first.amount,
                currency="EUR",
                status=second_status,
                idempotency_key="cle-2",
                paypal_order_id="ORDER-2",
                created_by_id=first.created_by_id,
            )
        )
        db.commit()


def _by_order(mission_id):
    with SessionLocal() as db:
        rows = db.query(Payment).filter_by(mission_id=mission_id)
        return {p.paypal_order_id: p.status for p in rows}


def test_encaissement_d_un_paiement_remplace_non_ignore(client, payment, paypal):
    # le payeur a valide l'ancienne commande pendant son remplacement
    _second_payment(payment, PAYMENT_FAILED, PAYMENT_PENDING)
    assert _send(client, _captured(order_id="ORDER-1")).status_code == 200
    assert _by_order(payment) == {
        "ORDER-1": PAYMENT_CAPTURED,
        "ORDER-2": PAYMENT_FAILED,
    }
    mission, _ = _state_mission(payment)
    assert mission.status == mission_models.MISSION_PAID


def test_nouvelle_commande_validee_apres_paiement_jamais_encaissee(
    client, payment, paypal
):
    # l'ancien paiement a ete encaisse, le plus recent est donc passe en echec
    # (la base interdit deux paiements ouverts pour une mission)
    _second_payment(payment, PAYMENT_CAPTURED, PAYMENT_FAILED)
    assert _send(client, _approved(order_id="ORDER-2")).status_code == 200
    assert paypal.captures == []  # pas de second debit
    assert _by_order(payment) == {
        "ORDER-1": PAYMENT_CAPTURED,
        "ORDER-2": PAYMENT_FAILED,
    }


def test_commande_remplacee_validee_jamais_encaissee(client, payment, paypal):
    _second_payment(payment, PAYMENT_FAILED, PAYMENT_PENDING)
    assert _send(client, _approved(order_id="ORDER-1")).status_code == 200
    assert paypal.captures == []


def test_double_encaissement_signale(client, payment, paypal, caplog):
    _second_payment(payment, PAYMENT_FAILED, PAYMENT_CAPTURED)
    assert _send(client, _captured(order_id="ORDER-1")).status_code == 200
    assert _by_order(payment) == {
        "ORDER-1": PAYMENT_FAILED,
        "ORDER-2": PAYMENT_CAPTURED,
    }
    assert "remboursement manuel" in caplog.text


def _state_mission(mission_id):
    with SessionLocal() as db:
        return db.get(mission_models.Mission, mission_id), None
