"""
Tests de sécurité — Détection force brute (R06)
Vérifie que le journal des connexions enregistre les tentatives
et que la détection de force brute fonctionne.
"""

from .conftest import PASSWORD


def test_echecs_consecutifs_enregistres_dans_le_journal(client):
    """Chaque tentative échouée crée une entrée dans login_events."""
    from backend.app.auth.models import LoginEvent
    from backend.app.database import SessionLocal

    for _ in range(3):
        client.post("/auth/login", data={"username": "absent@ex.com", "password": "mauvais"})

    db = SessionLocal()
    try:
        from sqlalchemy import func, select
        count = db.scalar(
            select(func.count(LoginEvent.id)).where(
                LoginEvent.email_attempted == "absent@ex.com",
                LoginEvent.success.is_(False),
            )
        )
        assert count == 3
    finally:
        db.close()


def test_connexion_reussie_enregistree(client, register, login):
    """Une connexion réussie est aussi journalisée (success=True)."""
    from backend.app.auth.models import LoginEvent
    from backend.app.database import SessionLocal

    email = "alice@example.com"
    register(email=email)
    login(email=email)

    db = SessionLocal()
    try:
        from sqlalchemy import func, select
        count = db.scalar(
            select(func.count(LoginEvent.id)).where(
                LoginEvent.email_attempted == email,
                LoginEvent.success.is_(True),
            )
        )
        assert count >= 1
    finally:
        db.close()


def test_mauvais_mdp_retourne_401(client, register):
    """Login avec mauvais mot de passe → 401."""
    register(email="alice@example.com")
    r = client.post(
        "/auth/login",
        data={"username": "alice@example.com", "password": "mauvais_mdp_123"},
    )
    assert r.status_code == 401


def test_utilisateur_inexistant_retourne_401(client):
    """Login avec email inexistant → 401."""
    r = client.post(
        "/auth/login",
        data={"username": "fantome@example.com", "password": "nimportequoi123"},
    )
    assert r.status_code == 401


def test_echec_journal_contient_raison(client):
    """L'entrée de journal pour un échec contient une failure_reason."""
    from backend.app.auth.models import LoginEvent
    from backend.app.database import SessionLocal

    email = "raison@ex.com"
    client.post("/auth/login", data={"username": email, "password": "mauvais"})

    db = SessionLocal()
    try:
        from sqlalchemy import select
        event = db.scalar(
            select(LoginEvent).where(
                LoginEvent.email_attempted == email,
                LoginEvent.success.is_(False),
            )
        )
        assert event is not None
        assert event.failure_reason is not None
    finally:
        db.close()


def test_admin_peut_consulter_journal(client):
    """L'admin peut lire le journal via GET /auth/admin/login-events."""
    import uuid

    from backend.app.auth.models import User
    from backend.app.auth.security import hash_password
    from backend.app.database import SessionLocal

    # Créer un admin directement en base (le rôle 'admin' n'est pas disponible à l'inscription)
    db = SessionLocal()
    try:
        admin = User(
            id=uuid.uuid4(),
            email="admin_bf@example.com",
            password_hash=hash_password(PASSWORD),
            role="admin",
            is_email_verified=True,
        )
        db.add(admin)
        db.commit()
    finally:
        db.close()

    r = client.post(
        "/auth/login",
        data={"username": "admin_bf@example.com", "password": PASSWORD},
    )
    token = r.json()["access_token"]

    r = client.get(
        "/auth/admin/login-events",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert r.status_code == 200
    assert isinstance(r.json(), list)


def test_non_admin_ne_peut_pas_consulter_journal(client, register, login):
    """Un utilisateur normal ne peut pas lire le journal → 403."""
    register(email="alice@example.com")
    r = login(email="alice@example.com")
    token = r.json()["access_token"]

    r = client.get(
        "/auth/admin/login-events",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert r.status_code == 403
