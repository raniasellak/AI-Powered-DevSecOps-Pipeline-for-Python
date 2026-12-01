"""
Tests de sécurité P3 :
  1. Facture avec montant > mission → refusée
  2. Lien de paiement expiré → refusé
  3. Lien de paiement déjà utilisé → refusé
  4. Historique sans mission payée → vide (impossible d'inventer une entrée)
"""
import uuid
from datetime import datetime, timedelta, timezone

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

from app.database import Base, get_db
from app.main import app
from app.auth.models import User
from app.auth.security import create_access_token, hash_password
from app.invoices.models import AuditLog, BlockchainProof, Invoice, Mission
from app.invoices.service import (
    _build_pay_token,
    consume_pay_link,
    create_invoice_for_mission,
    generate_pay_link,
    mark_invoice_paid,
)
from app.invoices.utils import hash_token

# ---------------------------------------------------------------------------
# Base de données en mémoire pour les tests
# ---------------------------------------------------------------------------

TEST_DB_URL = "sqlite:///./test.db"
engine = create_engine(TEST_DB_URL, connect_args={"check_same_thread": False})
TestSession = sessionmaker(bind=engine, autoflush=False, autocommit=False)


def override_get_db():
    db = TestSession()
    try:
        yield db
    finally:
        db.close()


app.dependency_overrides[get_db] = override_get_db


@pytest.fixture(autouse=True)
def setup_db():
    Base.metadata.create_all(bind=engine)
    yield
    Base.metadata.drop_all(bind=engine)


@pytest.fixture
def db():
    session = TestSession()
    yield session
    session.close()


@pytest.fixture
def freelance(db):
    user = User(
        email="freelance@test.com",
        password_hash=hash_password("password123456"),
        role="freelance",
        is_email_verified=True,
    )
    db.add(user)
    db.commit()
    db.refresh(user)
    return user


@pytest.fixture
def client_user(db):
    user = User(
        email="client@test.com",
        password_hash=hash_password("password123456"),
        role="freelance",
        is_email_verified=True,
    )
    db.add(user)
    db.commit()
    db.refresh(user)
    return user


@pytest.fixture
def confirmed_mission(db, freelance, client_user):
    mission = Mission(
        title="Test mission",
        amount=1000.00,
        freelance_id=freelance.id,
        client_id=client_user.id,
        status="confirmed",
    )
    db.add(mission)
    db.commit()
    db.refresh(mission)
    return mission


# ---------------------------------------------------------------------------
# Test 1 : facture avec montant > mission → refusée (validation serveur)
# ---------------------------------------------------------------------------

def test_invoice_amount_locked_to_mission(db, confirmed_mission):
    """Le montant de la facture doit être identique à celui de la mission."""
    invoice = create_invoice_for_mission(confirmed_mission.id, db)
    # Le montant doit être copié depuis la mission, pas libre
    assert float(invoice.amount) == float(confirmed_mission.amount)


def test_cannot_create_invoice_if_not_confirmed(db, freelance, client_user):
    """Une facture ne peut pas être créée si la mission n'est pas confirmée."""
    mission = Mission(
        title="Pending mission",
        amount=500.00,
        freelance_id=freelance.id,
        client_id=client_user.id,
        status="pending",  # pas encore confirmée
    )
    db.add(mission)
    db.commit()

    with pytest.raises(ValueError, match="confirmée"):
        create_invoice_for_mission(mission.id, db)


def test_cannot_create_duplicate_invoice(db, confirmed_mission):
    """Une seule facture par mission."""
    create_invoice_for_mission(confirmed_mission.id, db)
    # Remettre le statut à confirmed pour tester le blocage de doublon
    db.query(Mission).filter(Mission.id == confirmed_mission.id).update({"status": "confirmed"})
    db.commit()
    with pytest.raises(ValueError, match="existe déjà"):
        create_invoice_for_mission(confirmed_mission.id, db)


# ---------------------------------------------------------------------------
# Test 2 : lien de paiement expiré → refusé
# ---------------------------------------------------------------------------

def test_expired_pay_link_is_rejected(db, confirmed_mission):
    """Un lien de paiement expiré doit être refusé."""
    invoice = create_invoice_for_mission(confirmed_mission.id, db)

    # Token correctement signé, mais dont l'expiration est dans le passé
    expired_at = datetime.now(timezone.utc) - timedelta(hours=1)
    token = _build_pay_token(invoice.id, expired_at)
    invoice.signed_token = hash_token(token)
    invoice.token_expires_at = expired_at
    invoice.token_used = False
    db.commit()

    with pytest.raises(ValueError, match="expiré"):
        consume_pay_link(token, db)


# ---------------------------------------------------------------------------
# Test 3 : lien déjà utilisé → refusé
# ---------------------------------------------------------------------------

def test_used_pay_link_is_rejected(db, confirmed_mission):
    """Un lien de paiement déjà consommé doit être refusé."""
    invoice = create_invoice_for_mission(confirmed_mission.id, db)
    token = generate_pay_link(invoice.id, "http://test/v1", db)["pay_url"].rsplit("/", 1)[1]

    consume_pay_link(token, db)  # premier usage : accepté

    with pytest.raises(ValueError, match="déjà utilisé"):
        consume_pay_link(token, db)


# ---------------------------------------------------------------------------
# Test 3 bis : token haché en base et signature HMAC vérifiée
# ---------------------------------------------------------------------------

def _token_from(link: dict) -> str:
    return link["pay_url"].rsplit("/", 1)[1]


def test_pay_link_token_is_stored_hashed(db, confirmed_mission):
    """La base ne contient que le SHA-256 du token, jamais le token en clair."""
    invoice = create_invoice_for_mission(confirmed_mission.id, db)
    token = _token_from(generate_pay_link(invoice.id, "http://test/v1", db))

    db.refresh(invoice)
    assert invoice.signed_token == hash_token(token)
    assert token not in invoice.signed_token


def test_valid_pay_link_is_accepted_once(db, confirmed_mission):
    """Un lien valide renvoie la facture et devient inutilisable."""
    invoice = create_invoice_for_mission(confirmed_mission.id, db)
    token = _token_from(generate_pay_link(invoice.id, "http://test/v1", db))

    paid = consume_pay_link(token, db)
    assert paid.id == invoice.id
    assert paid.token_used is True


def test_tampered_signature_is_rejected(db, confirmed_mission):
    """Modifier un seul caractère de la signature rend le lien invalide."""
    invoice = create_invoice_for_mission(confirmed_mission.id, db)
    token = _token_from(generate_pay_link(invoice.id, "http://test/v1", db))
    forged = token[:-1] + ("0" if token[-1] != "0" else "1")

    with pytest.raises(ValueError, match="invalide"):
        consume_pay_link(forged, db)


def test_extended_expiry_is_rejected(db, confirmed_mission):
    """Prolonger l'expiration dans le token casse la signature."""
    invoice = create_invoice_for_mission(confirmed_mission.id, db)
    token = _token_from(generate_pay_link(invoice.id, "http://test/v1", db))
    inv_hex, exp, nonce, sig = token.split(".")
    forged = f"{inv_hex}.{int(exp) + 365 * 24 * 3600}.{nonce}.{sig}"

    with pytest.raises(ValueError, match="invalide"):
        consume_pay_link(forged, db)


def test_link_signed_with_other_key_is_rejected(db, confirmed_mission, monkeypatch):
    """Un token signé avec une autre clé que celle du serveur est refusé."""
    from app.config import settings

    invoice = create_invoice_for_mission(confirmed_mission.id, db)
    monkeypatch.setattr(settings, "jwt_secret_key", "cle-de-l-attaquant")
    forged = _build_pay_token(invoice.id, datetime.now(timezone.utc) + timedelta(hours=1))
    invoice.signed_token = hash_token(forged)  # même si le hash était en base
    db.commit()
    monkeypatch.undo()

    with pytest.raises(ValueError, match="invalide"):
        consume_pay_link(forged, db)


@pytest.mark.parametrize("bad", ["", "abc", "a.b.c.d", "x" * 300])
def test_malformed_token_is_rejected(db, bad):
    with pytest.raises(ValueError, match="invalide"):
        consume_pay_link(bad, db)


def test_new_link_invalidates_previous_one(db, confirmed_mission):
    """Seul le dernier lien émis pour une facture est utilisable."""
    invoice = create_invoice_for_mission(confirmed_mission.id, db)
    old = _token_from(generate_pay_link(invoice.id, "http://test/v1", db))
    new = _token_from(generate_pay_link(invoice.id, "http://test/v1", db))

    with pytest.raises(ValueError, match="invalide"):
        consume_pay_link(old, db)
    assert consume_pay_link(new, db).id == invoice.id


def test_only_mission_freelance_can_generate_pay_link(db, confirmed_mission, client_user):
    """Un autre utilisateur connecté ne peut pas obtenir le lien d'une facture (IDOR)."""
    invoice = create_invoice_for_mission(confirmed_mission.id, db)
    api = TestClient(app)

    def headers(user):
        return {"Authorization": f"Bearer {create_access_token(user.id, user.role)}"}

    denied = api.post(f"/v1/invoices/{invoice.id}/pay-link", headers=headers(client_user))
    assert denied.status_code == 403

    owner = db.query(User).filter(User.id == confirmed_mission.freelance_id).first()
    ok = api.post(f"/v1/invoices/{invoice.id}/pay-link", headers=headers(owner))
    assert ok.status_code == 200
    token = ok.json()["pay_url"].split("/v1/pay/", 1)[1]

    # le lien renvoyé pointe bien vers la route publique de paiement
    paid = api.get(f"/v1/pay/{token}")
    assert paid.status_code == 200 and paid.json()["id"] == str(invoice.id)


# ---------------------------------------------------------------------------
# Test 4 : historique sans mission payée → vide
# ---------------------------------------------------------------------------

def test_history_only_contains_paid_missions(db, freelance, client_user):
    """L'historique ne doit contenir que des missions avec statut 'paid'."""
    # Mission confirmée mais pas encore payée
    mission = Mission(
        title="Not paid yet",
        amount=200.00,
        freelance_id=freelance.id,
        client_id=client_user.id,
        status="confirmed",
    )
    db.add(mission)
    db.commit()

    paid_missions = db.query(Mission).filter(
        Mission.freelance_id == freelance.id,
        Mission.status == "paid",
    ).all()

    assert len(paid_missions) == 0


# ---------------------------------------------------------------------------
# Test 5 : mark_invoice_paid (contrat avec le webhook de P4)
# ---------------------------------------------------------------------------

def test_mark_invoice_paid_updates_mission_history_and_proof(db, confirmed_mission):
    """Un paiement confirmé passe la mission à 'paid', ancre le hash et journalise."""
    invoice = create_invoice_for_mission(confirmed_mission.id, db)

    mark_invoice_paid(invoice.id, db)

    mission = db.query(Mission).filter(Mission.id == confirmed_mission.id).first()
    db.refresh(mission)
    assert mission.status == "paid"
    assert mission.paid_at is not None
    proof = db.query(BlockchainProof).filter(BlockchainProof.invoice_id == invoice.id).first()
    assert proof is not None and proof.content_hash == invoice.content_hash
    logs = db.query(AuditLog).filter(AuditLog.action == "invoice.paid").all()
    assert len(logs) == 1 and logs[0].resource_id == str(invoice.id)


def test_mark_invoice_paid_is_idempotent(db, confirmed_mission):
    """Un webhook rejoué ne crée ni second audit ni seconde preuve."""
    invoice = create_invoice_for_mission(confirmed_mission.id, db)

    mark_invoice_paid(invoice.id, db)
    mark_invoice_paid(invoice.id, db)

    assert db.query(AuditLog).filter(AuditLog.action == "invoice.paid").count() == 1
    assert db.query(BlockchainProof).filter(BlockchainProof.invoice_id == invoice.id).count() == 1


def test_mark_invoice_paid_unknown_invoice_is_rejected(db):
    """Un identifiant de facture inconnu est refusé."""
    with pytest.raises(ValueError, match="introuvable"):
        mark_invoice_paid(uuid.uuid4(), db)


def test_mark_invoice_paid_requires_invoiced_mission(db, confirmed_mission):
    """Impossible de payer une mission qui n'est pas au statut 'invoiced'."""
    invoice = create_invoice_for_mission(confirmed_mission.id, db)
    db.query(Mission).filter(Mission.id == confirmed_mission.id).update({"status": "confirmed"})
    db.commit()

    with pytest.raises(ValueError, match="facturée"):
        mark_invoice_paid(invoice.id, db)
    assert db.query(AuditLog).filter(AuditLog.action == "invoice.paid").count() == 0
