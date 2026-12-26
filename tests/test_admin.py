"""Interface admin (P4, EF-32) : utilisateurs, transactions, alertes de fraude,
journal d'audit et moderation.

- seul le role admin y accede (401 sans jeton, 403 pour les autres roles)
- l'admin ne voit ni hash de mot de passe ni secret TOTP
- suspendre exige un motif, coupe les sessions et s'ecrit dans le journal chaine
- un admin ne peut ni se suspendre ni suspendre un autre admin
"""

import uuid
from decimal import Decimal

import pytest
from sqlalchemy import select

from backend.app.auth.models import RefreshToken, User
from backend.app.auth.refresh import issue_refresh_token
from backend.app.auth.security import create_access_token
from backend.app.config import settings
from backend.app.database import SessionLocal
from backend.app.missions import models as mission_models
from backend.app.payments.models import (
    PAYMENT_CAPTURED,
    PAYMENT_FAILED,
    PAYMENT_PENDING,
    Payment,
)

ADMIN_ROUTES = [
    "/admin/overview",
    "/admin/users",
    "/admin/payments",
    "/admin/fraud-alerts",
    "/admin/audit-log",
]


def _user(db, email, role) -> User:
    user = User(
        email=email, password_hash="non-utilise", role=role, totp_secret="SECRET"
    )
    db.add(user)
    db.flush()
    return user


def _headers(user: User) -> dict:
    return {"Authorization": f"Bearer {create_access_token(user.id, user.role)}"}


def _payment(db, mission, payer, status, amount, score, reasons=None, currency="MAD"):
    db.add(
        Payment(
            mission_id=mission.id,
            amount=Decimal(amount),
            currency=currency,
            status=status,
            idempotency_key=uuid.uuid4().hex,
            created_by_id=payer.id,
            fraud_score=score,
            fraud_reasons=reasons,
        )
    )


@pytest.fixture
def world(client):
    """Un admin, un deuxieme admin, une entreprise, un freelance et trois
    paiements (un encaisse, un en attente a risque, un echoue)."""
    with SessionLocal() as db:
        admin = _user(db, "admin@invoicepay.ma", "admin")
        admin2 = _user(db, "admin2@invoicepay.ma", "admin")
        company = _user(db, "finance@a.com", "entreprise")
        freelance = _user(db, "freelance@x.com", "freelance")
        missions = []
        for title in ("Logo", "Site web", "Mascotte"):
            mission = mission_models.Mission(
                title=title,
                amount=Decimal("1800.00"),
                freelance_id=freelance.id,
                client_id=company.id,
            )
            db.add(mission)
            missions.append(mission)
        db.flush()
        _payment(
            db,
            missions[0],
            company,
            PAYMENT_CAPTURED,
            "1800.00",
            20,
            "premier_paiement_au_freelance",
        )
        _payment(
            db,
            missions[1],
            company,
            PAYMENT_PENDING,
            "9500.00",
            75,
            "montant_inhabituel,juste_sous_le_seuil,premier_paiement_au_freelance",
        )
        _payment(db, missions[2], company, PAYMENT_FAILED, "900.00", 0)
        issue_refresh_token(db, freelance.id)
        db.commit()
        users = {
            "admin": admin,
            "admin2": admin2,
            "company": company,
            "freelance": freelance,
        }
        return {
            **{name: _headers(u) for name, u in users.items()},
            **{f"{name}_id": str(u.id) for name, u in users.items()},
        }


def _suspend(client, world, who="freelance", reason="Fraude signalee par la finance"):
    return client.patch(
        f"/admin/users/{world[who + '_id']}/status",
        json={"active": False, "reason": reason},
        headers=world["admin"],
    )


# --- Acces ---------------------------------------------------------------


@pytest.mark.parametrize("route", ADMIN_ROUTES)
def test_admin_routes_require_token(client, route):
    assert client.get(route).status_code == 401


@pytest.mark.parametrize("route", ADMIN_ROUTES)
@pytest.mark.parametrize("who", ["company", "freelance"])
def test_admin_routes_refuse_other_roles(client, world, route, who):
    assert client.get(route, headers=world[who]).status_code == 403


def test_non_admin_cannot_suspend(client, world):
    r = client.patch(
        f"/admin/users/{world['freelance_id']}/status",
        json={"active": False, "reason": "essai"},
        headers=world["company"],
    )
    assert r.status_code == 403


# --- Tableau de bord ---------------------------------------------------------


def test_overview_counts(client, world):
    r = client.get("/admin/overview", headers=world["admin"])
    assert r.status_code == 200
    data = r.json()
    assert data["users_total"] == 4
    assert data["users_suspended"] == 0
    assert data["payments_by_status"] == {"pending": 1, "captured": 1, "failed": 1}
    # seul le paiement encaisse compte, par devise
    assert Decimal(data["captured_totals"]["MAD"]) == Decimal("1800.00")
    assert data["fraud_alerts"] == 1
    assert data["fraud_alert_threshold"] == settings.fraud_alert_threshold
    assert data["audit_chain_valid"] is True


# --- Utilisateurs ------------------------------------------------------------


def test_users_list_hides_secrets(client, world):
    r = client.get("/admin/users", headers=world["admin"])
    assert r.status_code == 200
    assert len(r.json()) == 4
    for user in r.json():
        assert "password_hash" not in user
        assert "totp_secret" not in user


def test_users_search_and_role_filter(client, world):
    r = client.get("/admin/users", params={"q": "freelance"}, headers=world["admin"])
    assert [u["email"] for u in r.json()] == ["freelance@x.com"]
    r = client.get("/admin/users", params={"role": "admin"}, headers=world["admin"])
    assert {u["email"] for u in r.json()} == {
        "admin@invoicepay.ma",
        "admin2@invoicepay.ma",
    }


def test_users_search_is_not_injectable(client, world):
    r = client.get("/admin/users", params={"q": "' OR 1=1 --"}, headers=world["admin"])
    assert r.status_code == 200
    assert r.json() == []


def test_users_pagination_is_bounded(client, world):
    r = client.get("/admin/users", params={"limit": 1000}, headers=world["admin"])
    assert r.status_code == 422
    r = client.get("/admin/users", params={"limit": 2}, headers=world["admin"])
    assert len(r.json()) == 2


# --- Moderation --------------------------------------------------------------


def test_suspend_blocks_access_and_revokes_sessions(client, world):
    assert client.get("/auth/me", headers=world["freelance"]).status_code == 200
    r = _suspend(client, world)
    assert r.status_code == 200
    assert r.json()["is_active"] is False
    # l'access token deja emis est refuse tout de suite
    assert client.get("/auth/me", headers=world["freelance"]).status_code == 401
    with SessionLocal() as db:
        tokens = db.scalars(
            select(RefreshToken).where(
                RefreshToken.user_id == uuid.UUID(world["freelance_id"])
            )
        ).all()
        assert tokens and all(t.revoked_at is not None for t in tokens)


def test_suspension_is_written_to_audit_chain(client, world):
    _suspend(client, world, reason="Compte utilise par un tiers")
    r = client.get("/admin/audit-log", headers=world["admin"])
    assert r.status_code == 200
    data = r.json()
    assert data["chain_valid"] is True
    entry = data["items"][0]
    assert entry["action"] == "user.suspended"
    assert entry["resource_id"] == world["freelance_id"]
    assert entry["detail"] == "Compte utilise par un tiers"
    assert entry["actor_email"] == "admin@invoicepay.ma"


def test_reactivate(client, world):
    _suspend(client, world)
    r = client.patch(
        f"/admin/users/{world['freelance_id']}/status",
        json={"active": True, "reason": "Verification faite"},
        headers=world["admin"],
    )
    assert r.status_code == 200
    assert r.json()["is_active"] is True
    assert client.get("/auth/me", headers=world["freelance"]).status_code == 200
    actions = [
        e["action"]
        for e in client.get("/admin/audit-log", headers=world["admin"]).json()["items"]
    ]
    assert actions[:2] == ["user.reactivated", "user.suspended"]


def test_suspend_requires_reason(client, world):
    assert _suspend(client, world, reason="").status_code == 422


def test_admin_cannot_suspend_self(client, world):
    assert _suspend(client, world, who="admin").status_code == 400


def test_admin_cannot_suspend_other_admin(client, world):
    assert _suspend(client, world, who="admin2").status_code == 403


def test_suspend_unknown_user(client, world):
    r = client.patch(
        f"/admin/users/{uuid.uuid4()}/status",
        json={"active": False, "reason": "inconnu"},
        headers=world["admin"],
    )
    assert r.status_code == 404


def test_same_status_writes_nothing(client, world):
    r = client.patch(
        f"/admin/users/{world['freelance_id']}/status",
        json={"active": True, "reason": "deja actif"},
        headers=world["admin"],
    )
    assert r.status_code == 200
    assert client.get("/admin/audit-log", headers=world["admin"]).json()["entries"] == 0


# --- Transactions et fraude --------------------------------------------------


def test_payments_list_and_filter(client, world):
    r = client.get("/admin/payments", headers=world["admin"])
    assert r.status_code == 200
    assert len(r.json()) == 3
    r = client.get(
        "/admin/payments", params={"status": "captured"}, headers=world["admin"]
    )
    assert [p["mission_title"] for p in r.json()] == ["Logo"]
    assert r.json()[0]["fraud_reasons"] == ["premier_paiement_au_freelance"]


def test_payments_unknown_status(client, world):
    r = client.get(
        "/admin/payments", params={"status": "hacked"}, headers=world["admin"]
    )
    assert r.status_code == 422


def test_fraud_alerts_only_above_threshold(client, world):
    r = client.get("/admin/fraud-alerts", headers=world["admin"])
    assert r.status_code == 200
    alerts = r.json()
    assert [a["mission_title"] for a in alerts] == ["Site web"]
    assert alerts[0]["fraud_score"] == 75
    assert "montant_inhabituel" in alerts[0]["fraud_reasons"]
