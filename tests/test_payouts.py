"""Compte de versement du freelance (P4, EF-31).

- un seul compte par freelance, jamais pour un autre role
- creation et modification exigent le code MFA du titulaire
- une modification ne prend effet qu'apres le delai ; l'ancien compte reste
  actif d'ici la, et le titulaire peut annuler
- chaque etape est notifiee par email et ecrite dans le journal d'audit
- l'IBAN complet n'est jamais renvoye (API, emails, audit)
"""

import uuid
from datetime import UTC, datetime, timedelta

import pyotp
import pytest
from sqlalchemy import select

from backend.app.auth.models import User
from backend.app.auth.security import create_access_token
from backend.app.config import settings
from backend.app.database import SessionLocal
from backend.app.invoices.models import AuditLog
from backend.app.payments import mailer
from backend.app.payouts.models import PayoutAccount

URL = "/me/payout-account"
IBAN_1 = "FR14 2004 1010 0505 0001 3M02 606"
IBAN_2 = "DE89370400440532013000"
SECRET = pyotp.random_base32()


@pytest.fixture
def outbox(monkeypatch):
    sent = []
    monkeypatch.setattr(
        mailer, "send_email", lambda to, subject, body: sent.append((to, body))
    )
    return sent


@pytest.fixture
def users(client):
    with SessionLocal() as db:
        made = {
            "freelance": User(
                email="yasmine@freelance.ma",
                password_hash="non-utilise",
                role="freelance",
                totp_secret=SECRET,
                totp_enabled=True,
            ),
            "sans_mfa": User(
                email="karim@freelance.ma",
                password_hash="non-utilise",
                role="freelance",
            ),
            "entreprise": User(
                email="finance@atlas.ma",
                password_hash="non-utilise",
                role="entreprise",
                totp_secret=SECRET,
                totp_enabled=True,
            ),
        }
        db.add_all(made.values())
        db.commit()
        return {
            name: {"Authorization": f"Bearer {create_access_token(u.id, u.role)}"}
            for name, u in made.items()
        } | {"freelance_id": made["freelance"].id}


def _put(
    client, users, iban=IBAN_1, holder="Yasmine Alaoui", code=None, who="freelance"
):
    return client.put(
        URL,
        json={
            "holder_name": holder,
            "iban": iban,
            "code": code or pyotp.TOTP(SECRET).now(),
        },
        headers=users[who],
    )


def _audit_actions():
    with SessionLocal() as db:
        return [a.action for a in db.scalars(select(AuditLog).order_by(AuditLog.seq))]


def _expire_delay(users):
    with SessionLocal() as db:
        account = db.scalar(
            select(PayoutAccount).where(PayoutAccount.user_id == users["freelance_id"])
        )
        account.pending_effective_at = datetime.now(UTC) - timedelta(minutes=1)
        db.commit()


# --- Acces et MFA ------------------------------------------------------------


def test_sans_jeton(client):
    assert client.get(URL).status_code == 401


def test_reserve_aux_freelances(client, users, outbox):
    assert _put(client, users, who="entreprise").status_code == 403
    assert client.get(URL, headers=users["entreprise"]).status_code == 403


def test_mfa_obligatoire(client, users, outbox):
    r = _put(client, users, who="sans_mfa")
    assert r.status_code == 403
    assert "MFA" in r.json()["detail"]


def test_code_mfa_faux(client, users, outbox):
    assert _put(client, users, code="000000").status_code == 401
    assert client.get(URL, headers=users["freelance"]).status_code == 404


@pytest.mark.parametrize(
    "iban", ["FR1420041010050500013M02607", "PAS-UN-IBAN", "FR14", "1234567890123456"]
)
def test_iban_invalide(client, users, outbox, iban):
    assert _put(client, users, iban=iban).status_code == 422


# --- Creation ----------------------------------------------------------------


def test_creation_active_tout_de_suite(client, users, outbox):
    r = _put(client, users)
    assert r.status_code == 201
    data = r.json()
    assert data["iban_masked"] == "FR** **** **** 2606"
    assert data["pending_change"] is None
    assert "20041010050500013" not in r.text
    assert len(outbox) == 1 and outbox[0][0] == "yasmine@freelance.ma"
    assert _audit_actions() == ["payout.created"]


def test_un_seul_compte_par_freelance(client, users, outbox):
    _put(client, users)
    _put(client, users, iban=IBAN_2)
    with SessionLocal() as db:
        assert db.query(PayoutAccount).count() == 1


# --- Modification avec delai -------------------------------------------------


def test_modification_attend_le_delai(client, users, outbox):
    _put(client, users)
    r = _put(client, users, iban=IBAN_2, holder="Yasmine A.")
    assert r.status_code == 202
    data = r.json()
    # l'ancien compte reste celui des versements
    assert data["iban_masked"] == "FR** **** **** 2606"
    pending = data["pending_change"]
    assert pending["iban_masked"] == "DE** **** **** 3000"
    effective = datetime.fromisoformat(pending["effective_at"])
    expected = datetime.now(UTC) + timedelta(hours=settings.payout_change_delay_hours)
    assert abs((effective - expected).total_seconds()) < 60
    # notification avec l'ancien et le nouveau compte, masques
    body = outbox[-1][1]
    assert "DE** **** **** 3000" in body and "FR** **** **** 2606" in body
    assert "annulez" in body
    assert _audit_actions() == ["payout.created", "payout.change_requested"]


def test_modification_active_apres_le_delai(client, users, outbox):
    _put(client, users)
    _put(client, users, iban=IBAN_2, holder="Yasmine A.")
    _expire_delay(users)
    data = client.get(URL, headers=users["freelance"]).json()
    assert data["iban_masked"] == "DE** **** **** 3000"
    assert data["holder_name"] == "Yasmine A."
    assert data["pending_change"] is None
    assert _audit_actions()[-1] == "payout.change_applied"


def test_annulation_sans_mfa(client, users, outbox):
    _put(client, users)
    _put(client, users, iban=IBAN_2)
    r = client.delete(f"{URL}/pending", headers=users["freelance"])
    assert r.status_code == 200
    assert r.json()["pending_change"] is None
    assert r.json()["iban_masked"] == "FR** **** **** 2606"
    assert "annulee" in outbox[-1][1]
    assert _audit_actions()[-1] == "payout.change_cancelled"
    assert (
        client.delete(f"{URL}/pending", headers=users["freelance"]).status_code == 404
    )


def test_annulation_trop_tard(client, users, outbox):
    _put(client, users)
    _put(client, users, iban=IBAN_2)
    _expire_delay(users)
    r = client.delete(f"{URL}/pending", headers=users["freelance"])
    assert r.status_code == 409


def test_meme_compte_ne_cree_pas_de_demande(client, users, outbox):
    _put(client, users)
    r = _put(client, users)
    assert r.status_code == 200
    assert r.json()["pending_change"] is None
    assert _audit_actions() == ["payout.created"]


def test_iban_complet_jamais_dans_emails_ni_audit(client, users, outbox):
    _put(client, users)
    _put(client, users, iban=IBAN_2)
    client.delete(f"{URL}/pending", headers=users["freelance"])
    for _, body in outbox:
        assert "20041010050500013" not in body and "370400440532013" not in body
    with SessionLocal() as db:
        for entry in db.scalars(select(AuditLog)):
            assert "370400440532013" not in (entry.detail or "")
            assert entry.resource_id != str(uuid.UUID(int=0))
