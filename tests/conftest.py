import os
import tempfile

import pytest

# Configuration de test : definie AVANT d'importer l'application,
# pour ne jamais utiliser le .env ni la base de developpement.
_tmp_dir = tempfile.mkdtemp()
_db_file = os.path.join(_tmp_dir, "test.db")
os.chdir(_tmp_dir)  # aucun .env local n'est lu pendant les tests
os.environ["JWT_SECRET_KEY"] = "cle-de-test-uniquement-pas-un-vrai-secret"
os.environ["DATABASE_URL"] = f"sqlite:///{_db_file}"

from fastapi.testclient import TestClient  # noqa: E402

from backend.app.database import Base, engine  # noqa: E402
from backend.app.main import app  # noqa: E402

PASSWORD = "MotDePasseSolide123!"


@pytest.fixture
def client():
    """Client HTTP sur une base vide a chaque test."""
    Base.metadata.drop_all(bind=engine)
    Base.metadata.create_all(bind=engine)
    with TestClient(app) as c:
        yield c


@pytest.fixture
def register(client):
    def _register(email="alice@example.com", password=PASSWORD, **extra):
        return client.post(
            "/auth/register", json={"email": email, "password": password, **extra}
        )

    return _register


@pytest.fixture
def login(client):
    def _login(email="alice@example.com", password=PASSWORD):
        return client.post(
            "/auth/login", data={"username": email, "password": password}
        )

    return _login
