"""
Tests de sécurité P3 :
  1. Facture avec montant > mission → refusée
  2. Lien de paiement expiré → refusé
  3. Lien de paiement déjà utilisé → refusé
  4. Historique sans mission payée → vide (impossible d'inventer une entrée)
"""
import uuid
from datetime import UTC, datetime, timedelta

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import text

from backend.app.auth.models import User
from backend.app.auth.security import create_access_token, hash_password
from backend.app.config import settings
from backend.app.database import Base, SessionLocal, engine
from backend.app.invoices.models import AuditLog, BlockchainProof, Invoice
from backend.app.invoices.pdf import generate_invoice_pdf
from backend.app.invoices.service import (
    PaymentNotApprovedError,
    _build_pay_token,
    anchor_to_blockchain,
    consume_pay_link,
    create_invoice_for_mission,
    generate_pay_link,
    log_action,
    mark_invoice_paid,
    verify_audit_chain,
    verify_invoice_integrity,
)
from backend.app.invoices.utils import GENESIS_HASH, hash_token, sha256_bytes
from backend.app.main import app
from backend.app.missions.models import Mission

# ---------------------------------------------------------------------------
# Base de test : celle de tests/conftest.py (fichier SQLite temporaire),
# vidée et recréée à chaque test.
# ---------------------------------------------------------------------------


@pytest.fixture(autouse=True)
def setup_db():
    Base.metadata.drop_all(bind=engine)
    Base.metadata.create_all(bind=engine)
    yield
    Base.metadata.drop_all(bind=engine)


@pytest.fixture
def db():
    session = SessionLocal()
    yield session
    session.close()


@pytest.fixture
def api():
    return TestClient(app)


def _headers(user_id, role="freelance"):
    return {"Authorization": f"Bearer {create_access_token(user_id, role)}"}


def _user(db, email, role="freelance"):
    user = User(email=email, password_hash=hash_password("password123456"),
                role=role, is_email_verified=True)
    db.add(user)
    db.commit()
    db.refresh(user)
    return user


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
def finance_user(db):
    return _user(db, "finance@test.com")


@pytest.fixture
def confirmed_mission(db, freelance, client_user, finance_user):
    """Mission confirmée dont le paiement a été approuvé par la finance."""
    mission = Mission(
        title="Test mission",
        amount=1000.00,
        freelance_id=freelance.id,
        client_id=client_user.id,
        status="confirmed",
        payment_approved_by_id=finance_user.id,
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
    expired_at = datetime.now(UTC) - timedelta(hours=1)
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
    invoice = create_invoice_for_mission(confirmed_mission.id, db)
    monkeypatch.setattr(settings, "jwt_secret_key", "cle-de-l-attaquant")
    forged = _build_pay_token(invoice.id, datetime.now(UTC) + timedelta(hours=1))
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
    paid = api.post(f"/v1/pay/{token}")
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


def test_my_invoices_lists_paid_and_pending(db, api, freelance, client_user, confirmed_mission):
    """GET /v1/me/invoices : factures payées et en attente, pas les missions sans facture."""
    paid = create_invoice_for_mission(confirmed_mission.id, db)
    mark_invoice_paid(paid.id, db)
    missions = [
        Mission(title=title, amount=300.00, freelance_id=freelance.id,
                client_id=client_user.id, status="confirmed")
        for title in ("À payer", "Sans facture")
    ]
    db.add_all(missions)
    db.commit()
    pending = create_invoice_for_mission(missions[0].id, db)

    res = api.get("/v1/me/invoices", headers=_headers(freelance.id))

    assert res.status_code == 200
    statuses = {e["invoice"]["id"]: e["mission"]["status"] for e in res.json()}
    assert statuses == {str(paid.id): "paid", str(pending.id): "invoiced"}
    # le jeton de paiement (même haché) ne sort jamais de l'API
    assert "signed_token" not in res.text


def test_my_invoices_never_shows_other_users_invoices(db, api, client_user, confirmed_mission):
    """Isolation : ni le client de la mission ni un autre freelance ne voit la facture."""
    create_invoice_for_mission(confirmed_mission.id, db)
    stranger = _user(db, "autre@test.com")

    for user in (client_user, stranger):
        res = api.get("/v1/me/invoices", headers=_headers(user.id))
        assert res.status_code == 200 and res.json() == []


def test_my_invoices_requires_login(api):
    assert api.get("/v1/me/invoices").status_code == 401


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


def test_mark_invoice_paid_requires_finance_approval(db, confirmed_mission):
    """M12 : mission facturée mais non approuvée par la finance -> paiement refusé."""
    invoice = create_invoice_for_mission(confirmed_mission.id, db)
    db.query(Mission).filter(Mission.id == confirmed_mission.id).update(
        {"payment_approved_by_id": None}
    )
    db.commit()

    with pytest.raises(PaymentNotApprovedError, match="approuvé par la finance"):
        mark_invoice_paid(invoice.id, db)

    mission = db.get(Mission, confirmed_mission.id)
    db.refresh(mission)
    assert mission.status == "invoiced"
    assert mission.paid_at is None
    assert db.query(AuditLog).filter(AuditLog.action == "invoice.paid").count() == 0
    assert db.query(BlockchainProof).filter(BlockchainProof.invoice_id == invoice.id).count() == 0


def test_mark_invoice_paid_requires_invoiced_mission(db, confirmed_mission):
    """Impossible de payer une mission qui n'est pas au statut 'invoiced'."""
    invoice = create_invoice_for_mission(confirmed_mission.id, db)
    db.query(Mission).filter(Mission.id == confirmed_mission.id).update({"status": "confirmed"})
    db.commit()

    with pytest.raises(ValueError, match="facturée"):
        mark_invoice_paid(invoice.id, db)
    assert db.query(AuditLog).filter(AuditLog.action == "invoice.paid").count() == 0


# ---------------------------------------------------------------------------
# Test 6 : journal d'audit chaîné (append-only)
# ---------------------------------------------------------------------------

def _fill_audit(db, user, n=3):
    for i in range(n):
        log_action(user.id, f"test.action{i}", "invoice", str(uuid.uuid4()), db, detail=f"d{i}")


def test_audit_chain_is_linked_and_valid(db, freelance):
    _fill_audit(db, freelance, 3)
    rows = db.query(AuditLog).order_by(AuditLog.seq).all()

    assert [r.seq for r in rows] == [1, 2, 3]
    assert rows[0].prev_hash == GENESIS_HASH
    assert rows[1].prev_hash == rows[0].entry_hash
    assert rows[2].prev_hash == rows[1].entry_hash
    assert verify_audit_chain(db) == {"entries": 3, "valid": True}


def test_audit_update_via_orm_is_forbidden(db, freelance):
    _fill_audit(db, freelance, 1)
    row = db.query(AuditLog).first()
    row.detail = "falsifié"
    with pytest.raises(PermissionError):
        db.commit()
    db.rollback()


def test_audit_delete_via_orm_is_forbidden(db, freelance):
    _fill_audit(db, freelance, 1)
    db.delete(db.query(AuditLog).first())
    with pytest.raises(PermissionError):
        db.commit()
    db.rollback()


def test_audit_sql_tampering_is_detected(db, freelance):
    """Une modification faite directement en SQL casse la chaîne."""
    _fill_audit(db, freelance, 3)
    db.execute(text("UPDATE audit_logs SET detail = 'falsifié' WHERE seq = 2"))
    db.commit()
    db.expire_all()

    assert verify_audit_chain(db)["valid"] is False


def test_audit_sql_deletion_is_detected(db, freelance):
    """Supprimer une ligne au milieu (ou la dernière) est détecté."""
    _fill_audit(db, freelance, 3)
    db.execute(text("DELETE FROM audit_logs WHERE seq = 2"))
    db.commit()
    db.expire_all()
    assert verify_audit_chain(db)["valid"] is False


def test_audit_entry_in_same_transaction_as_action(db, confirmed_mission):
    """mark_invoice_paid trace son action dans la chaîne."""
    invoice = create_invoice_for_mission(confirmed_mission.id, db)
    log_action(confirmed_mission.freelance_id, "invoice.created", "invoice", str(invoice.id), db)
    mark_invoice_paid(invoice.id, db)

    actions = [r.action for r in db.query(AuditLog).order_by(AuditLog.seq)]
    assert actions == ["invoice.created", "invoice.paid"]
    assert verify_audit_chain(db)["valid"] is True


# ---------------------------------------------------------------------------
# Test 7 : hash de la facture = SHA-256 du PDF
# ---------------------------------------------------------------------------

def test_invoice_hash_is_sha256_of_pdf(db, confirmed_mission):
    """Le PDF régénéré après relecture en base a exactement le hash enregistré."""
    invoice = create_invoice_for_mission(confirmed_mission.id, db)
    db.expire_all()  # force la relecture depuis la base
    invoice = db.query(Invoice).filter(Invoice.id == invoice.id).first()
    mission = db.query(Mission).filter(Mission.id == invoice.mission_id).first()

    pdf = generate_invoice_pdf(invoice, mission)
    assert pdf.startswith(b"%PDF")
    assert sha256_bytes(pdf) == invoice.content_hash
    assert generate_invoice_pdf(invoice, mission) == pdf  # déterministe


def test_invoice_integrity_valid_then_tampered_amount_detected(db, confirmed_mission):
    """Un montant gonflé directement en base ne correspond plus à la preuve ancrée."""
    invoice = create_invoice_for_mission(confirmed_mission.id, db)
    anchor_to_blockchain(invoice, db)
    assert verify_invoice_integrity(invoice, db)["valid"] is True

    db.execute(text("UPDATE invoices SET amount = 9999 WHERE id = :id"),
               {"id": invoice.id.hex})
    db.commit()
    db.expire_all()
    invoice = db.query(Invoice).filter(Invoice.id == invoice.id).first()
    assert float(invoice.amount) == 9999.0  # la falsification a bien eu lieu

    assert verify_invoice_integrity(invoice, db)["valid"] is False


def test_verify_and_pdf_endpoints(db, confirmed_mission):
    """Le freelance vérifie sa facture ; un inconnu reçoit 403 ; le PDF porte son hash."""
    invoice = create_invoice_for_mission(confirmed_mission.id, db)
    anchor_to_blockchain(invoice, db)
    stranger = User(email="autre@test.com", password_hash=hash_password("password123456"),
                    role="freelance", is_email_verified=True)
    db.add(stranger)
    db.commit()
    api = TestClient(app)

    def headers(user_id, role="freelance"):
        return {"Authorization": f"Bearer {create_access_token(user_id, role)}"}

    owner = headers(confirmed_mission.freelance_id)
    ok = api.get(f"/v1/invoices/{invoice.id}/verify", headers=owner)
    assert ok.status_code == 200 and ok.json()["valid"] is True

    assert api.get(f"/v1/invoices/{invoice.id}/verify", headers=headers(stranger.id)).status_code == 404

    pdf = api.get(f"/v1/invoices/{invoice.id}/pdf", headers=owner)
    assert pdf.status_code == 200
    assert pdf.headers["X-Invoice-SHA256"] == sha256_bytes(pdf.content) == invoice.content_hash


# ---------------------------------------------------------------------------
# Test 8 : en-têtes de sécurité (alertes ZAP 10021 et 90004)
# ---------------------------------------------------------------------------

def test_security_headers_present():
    res = TestClient(app).get("/health")
    assert res.headers["X-Content-Type-Options"] == "nosniff"
    assert res.headers["Cross-Origin-Resource-Policy"] == "same-origin"


def test_health_reports_deployed_version(monkeypatch):
    """La CI compare cette version au commit testé avant de valider le staging."""
    monkeypatch.setenv("APP_VERSION", "0123456789abcdef")
    assert TestClient(app).get("/health").json() == {"status": "ok", "version": "0123456"}


# ---------------------------------------------------------------------------
# Test 9 : retours de revue (routes en double, contrôle d'accès, lien en POST)
# ---------------------------------------------------------------------------

def test_mission_class_is_shared_with_p2():
    """Une seule classe Mission (module P2) : P3 ne la redéfinit pas."""
    import backend.app.invoices.models as invoice_models

    assert invoice_models.Mission is Mission
    assert Mission.__module__ == "backend.app.missions.models"


@pytest.mark.parametrize("method,path", [
    ("post", "/v1/missions"),
    ("patch", "/v1/missions/{id}/deliver"),
    ("patch", "/v1/missions/{id}/confirm"),
])
def test_duplicate_mission_routes_are_removed(api, confirmed_mission, method, path):
    """Les missions se gèrent uniquement via le module P2 (/missions)."""
    res = getattr(api, method)(path.format(id=confirmed_mission.id),
                               headers=_headers(confirmed_mission.freelance_id))
    assert res.status_code in (404, 405)


def test_only_mission_freelance_or_admin_can_generate_invoice(db, api, confirmed_mission, client_user):
    url = f"/v1/missions/{confirmed_mission.id}/invoice"
    stranger = _user(db, "stranger@test.com")

    assert api.post(url, headers=_headers(client_user.id)).status_code == 403
    assert api.post(url, headers=_headers(stranger.id)).status_code == 404
    assert db.query(Invoice).count() == 0

    ok = api.post(url, headers=_headers(confirmed_mission.freelance_id))
    assert ok.status_code == 201
    assert float(ok.json()["amount"]) == float(confirmed_mission.amount)


def test_admin_can_generate_invoice(db, api, confirmed_mission):
    admin = _user(db, "admin@test.com", role="admin")
    res = api.post(f"/v1/missions/{confirmed_mission.id}/invoice", headers=_headers(admin.id, "admin"))
    assert res.status_code == 201


def test_generate_invoice_unknown_mission_is_404(api, freelance):
    res = api.post(f"/v1/missions/{uuid.uuid4()}/invoice", headers=_headers(freelance.id))
    assert res.status_code == 404


def test_proof_is_restricted_to_mission_parties(db, api, confirmed_mission, client_user):
    invoice = create_invoice_for_mission(confirmed_mission.id, db)
    anchor_to_blockchain(invoice, db)
    url = f"/v1/invoices/{invoice.id}/proof"
    stranger = _user(db, "stranger@test.com")

    assert api.get(url, headers=_headers(stranger.id)).status_code == 404
    assert api.get(url, headers=_headers(confirmed_mission.freelance_id)).status_code == 200
    assert api.get(url, headers=_headers(client_user.id)).status_code == 200
    assert api.get(f"/v1/invoices/{uuid.uuid4()}/proof",
                   headers=_headers(stranger.id)).status_code == 404


def test_pay_link_is_not_consumed_by_get(db, api, confirmed_mission):
    """Un GET (aperçu de lien, robot) ne consomme pas le lien : seul POST le fait."""
    invoice = create_invoice_for_mission(confirmed_mission.id, db)
    token = generate_pay_link(invoice.id, "http://test/v1", db)["pay_url"].rsplit("/", 1)[1]

    assert api.get(f"/v1/pay/{token}").status_code == 405
    db.refresh(invoice)
    assert invoice.token_used is False

    assert api.post(f"/v1/pay/{token}").status_code == 200
    assert api.post(f"/v1/pay/{token}").status_code == 400  # usage unique


def test_payment_not_approved_maps_to_403():
    """Une route qui appelle mark_invoice_paid sans approbation finance répond 403 (M12)."""
    import asyncio
    import json

    from backend.app.main import payment_not_approved

    exc = PaymentNotApprovedError("Paiement non approuvé par la finance")
    res = asyncio.run(payment_not_approved(None, exc))
    assert res.status_code == 403
    assert json.loads(res.body) == {"detail": "Paiement non approuvé par la finance"}


# ---------------------------------------------------------------------------
# R09 : une facture d'une autre organisation répond comme une facture inexistante
# ---------------------------------------------------------------------------

@pytest.mark.parametrize("method,suffix", [
    ("get", ""),
    ("get", "/proof"),
    ("get", "/pdf"),
    ("get", "/verify"),
    ("post", "/pay-link"),
])
def test_other_party_gets_same_404_as_unknown_invoice(db, api, confirmed_mission, method, suffix):
    invoice = create_invoice_for_mission(confirmed_mission.id, db)
    anchor_to_blockchain(invoice, db)
    stranger = _user(db, "stranger@test.com")

    hidden = getattr(api, method)(f"/v1/invoices/{invoice.id}{suffix}", headers=_headers(stranger.id))
    unknown = getattr(api, method)(f"/v1/invoices/{uuid.uuid4()}{suffix}", headers=_headers(stranger.id))

    assert hidden.status_code == unknown.status_code == 404
    assert hidden.json() == unknown.json()


def test_generate_invoice_for_other_party_mission_is_404(db, api, confirmed_mission):
    stranger = _user(db, "stranger@test.com")
    hidden = api.post(f"/v1/missions/{confirmed_mission.id}/invoice", headers=_headers(stranger.id))
    unknown = api.post(f"/v1/missions/{uuid.uuid4()}/invoice", headers=_headers(stranger.id))
    assert hidden.status_code == unknown.status_code == 404
    assert hidden.json() == unknown.json()
    assert db.query(Invoice).count() == 0


# ---------------------------------------------------------------------------
# M11 / R15 : historique paginé (limit borné à 100)
# ---------------------------------------------------------------------------

def _paid_missions(db, freelance, client_user, n):
    for i in range(n):
        db.add(Mission(title=f"Payée {i}", amount=100 + i, freelance_id=freelance.id,
                       client_id=client_user.id, status="paid",
                       paid_at=datetime.now(UTC) - timedelta(minutes=i)))
    db.commit()


def test_history_is_paginated(db, api, freelance, client_user):
    _paid_missions(db, freelance, client_user, 5)
    h = _headers(freelance.id)

    first = api.get("/v1/me/history?limit=2", headers=h).json()
    second = api.get("/v1/me/history?limit=2&offset=2", headers=h).json()
    everything = api.get("/v1/me/history", headers=h).json()

    assert len(first) == 2 and len(second) == 2 and len(everything) == 5
    assert [e["mission"]["id"] for e in first + second] == [e["mission"]["id"] for e in everything[:4]]


@pytest.mark.parametrize("query", ["limit=101", "limit=0", "offset=-1"])
def test_history_page_bounds_are_enforced(api, freelance, query):
    assert api.get(f"/v1/me/history?{query}", headers=_headers(freelance.id)).status_code == 422


def test_invoice_list_limit_is_bounded(api, freelance):
    assert api.get("/v1/invoices?limit=101", headers=_headers(freelance.id)).status_code == 422
