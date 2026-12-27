"""Recu de paiement (P4, EF-30) envoye aux deux parties.

- un recu au freelance et un au cote payeur, seulement apres un encaissement
  confirme par le webhook signe
- aucun recu pour un paiement refuse, un montant incoherent ou un rejeu
- un serveur mail en panne n'annule pas le paiement enregistre
"""

import smtplib

import pytest

from backend.app.config import settings
from backend.app.database import SessionLocal
from backend.app.payments import mailer, receipt
from backend.app.payments.models import PAYMENT_CAPTURED, Payment
from tests.test_payments_webhook import (  # noqa: F401  (fixtures)
    _captured,
    _send,
    payment,
    paypal,
)

# Les fixtures du webhook (mission facturee + faux PayPal) servent a chaque test
pytestmark = pytest.mark.usefixtures("payment", "paypal")


@pytest.fixture
def outbox(monkeypatch):
    sent = []
    monkeypatch.setattr(
        receipt, "_deliver", lambda to, subject, body: sent.append((to, subject, body))
    )
    return sent


def test_recu_envoye_aux_deux_parties(client, outbox):
    assert _send(client, _captured()).status_code == 200
    recipients = sorted(to for to, _, _ in outbox)
    # freelance paye, finance qui a paye, client de la mission (manager)
    assert recipients == ["finance@a.com", "freelance@a.com", "manager@a.com"]
    _, subject, body = next(m for m in outbox if m[0] == "freelance@a.com")
    assert subject.startswith("InvoicePay - Recu de paiement INV-")
    assert "Vous avez ete paye." in body
    assert "1800.00 EUR" in body
    assert "Mission : Logo" in body
    assert "ORDER-1" in body


def test_pas_de_recu_si_paiement_refuse(client, outbox):
    event = _captured()
    event["event_type"] = "PAYMENT.CAPTURE.DENIED"
    assert _send(client, event).status_code == 200
    assert outbox == []


def test_pas_de_recu_si_montant_incoherent(client, outbox):
    assert _send(client, _captured(value="1.00")).status_code == 200
    assert outbox == []


def test_un_seul_recu_par_paiement_meme_si_rejeu(client, outbox):
    event = _captured()
    _send(client, event)
    _send(client, event)
    # le deuxieme envoi est ignore (anti-rejeu) : pas de deuxieme recu
    assert len(outbox) == 3


def test_panne_smtp_ne_change_pas_le_paiement(client, monkeypatch, caplog):
    monkeypatch.setattr(settings, "smtp_user", "invoicepay@test.ma")

    class BrokenSMTP:
        def __init__(self, *args, **kwargs):
            raise smtplib.SMTPConnectError(421, "indisponible")

    monkeypatch.setattr(mailer.smtplib, "SMTP", BrokenSMTP)
    assert _send(client, _captured()).status_code == 200
    with SessionLocal() as db:
        assert db.query(Payment).one().status == PAYMENT_CAPTURED
    assert "Echec d'envoi" in caplog.text
