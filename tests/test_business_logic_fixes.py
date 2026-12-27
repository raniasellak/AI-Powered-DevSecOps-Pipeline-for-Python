import pytest
from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker
from sqlalchemy.pool import StaticPool

from backend.app.auth.models import Organisation, OrganisationMember, User
from backend.app.auth.security import create_access_token, hash_password
from backend.app.database import Base, get_db
from backend.app.invoices.service import (
    anchor_to_blockchain,
    create_invoice_for_mission,
)
from backend.app.main import app
from backend.app.missions.models import MISSION_CONFIRMED, Mission


def _headers(user: User) -> dict[str, str]:
    token = create_access_token(user.id, user.role)
    return {"Authorization": f"Bearer {token}"}


@pytest.fixture
def db_session():
    engine = create_engine(
        "sqlite://",
        connect_args={"check_same_thread": False},
        poolclass=StaticPool,
    )
    Base.metadata.create_all(engine)
    TestingSession = sessionmaker(bind=engine)
    session = TestingSession()
    try:
        yield session
    finally:
        session.close()
        engine.dispose()


@pytest.fixture
def api(db_session):
    def _override():
        yield db_session

    app.dependency_overrides[get_db] = _override
    yield TestClient(app)
    app.dependency_overrides.clear()


def test_freelancers_public_list_hides_private_email_and_clamps_limit(api, db_session):
    freelance = User(
        email="secret.freelance@example.com",
        password_hash=hash_password("StrongPassword123!"),
        role="freelance",
        display_name="",
        skills="Flutter,FastAPI",
        location="Casablanca",
    )
    db_session.add(freelance)
    db_session.commit()

    resp = api.get("/auth/freelancers")
    assert resp.status_code == 200
    items = resp.json()
    assert len(items) == 1
    assert items[0]["display_name"] == "secret.freelance"
    assert "email" not in items[0]
    assert "totp_enabled" not in items[0]
    assert "is_email_verified" not in items[0]

    bad_limit = api.get("/auth/freelancers?limit=500")
    assert bad_limit.status_code == 422


def test_update_profile_validates_avatar_and_allows_clearing_fields(api, db_session):
    user = User(
        email="profile.edit@example.com",
        password_hash=hash_password("StrongPassword123!"),
        role="freelance",
        bio="Initial bio",
        avatar_url="https://example.com/old.png",
    )
    db_session.add(user)
    db_session.commit()

    bad = api.patch(
        "/auth/me",
        json={"avatar_url": "javascript:alert(1)"},
        headers=_headers(user),
    )
    assert bad.status_code == 422

    cleared = api.patch(
        "/auth/me",
        json={"bio": "   ", "avatar_url": ""},
        headers=_headers(user),
    )
    assert cleared.status_code == 200
    body = cleared.json()
    assert body["bio"] is None
    assert body["avatar_url"] is None


def test_members_include_email_and_display_name(api, db_session):
    owner = User(
        email="owner.org@example.com",
        password_hash=hash_password("StrongPassword123!"),
        role="entreprise",
        display_name="Owner Co",
    )
    db_session.add(owner)
    db_session.flush()

    org = Organisation(name="Test Org Logic", owner_id=owner.id)
    db_session.add(org)
    db_session.flush()

    db_session.add(
        OrganisationMember(organisation_id=org.id, user_id=owner.id, org_role="owner")
    )
    db_session.commit()

    invite_resp = api.post(
        f"/organisations/{org.id}/members",
        json={"email": "new.invitee@example.com", "org_role": "manager"},
        headers=_headers(owner),
    )
    assert invite_resp.status_code == 201
    invited = invite_resp.json()
    assert invited["email"] == "new.invitee@example.com"
    assert invited["display_name"] == "new.invitee"

    list_resp = api.get(f"/organisations/{org.id}/members", headers=_headers(owner))
    assert list_resp.status_code == 200
    emails = {m["email"] for m in list_resp.json()}
    assert {"owner.org@example.com", "new.invitee@example.com"} <= emails


def test_list_and_get_invoices_and_client_pdf_access(api, db_session):
    freelance = User(
        email="fl.inv@example.com",
        password_hash=hash_password("StrongPassword123!"),
        role="freelance",
    )
    client = User(
        email="client.inv@example.com",
        password_hash=hash_password("StrongPassword123!"),
        role="entreprise",
    )
    stranger = User(
        email="stranger.inv@example.com",
        password_hash=hash_password("StrongPassword123!"),
        role="freelance",
    )
    db_session.add_all([freelance, client, stranger])
    db_session.flush()

    mission = Mission(
        title="Audit sécurité mobile",
        amount=4500.00,
        status=MISSION_CONFIRMED,
        freelance_id=freelance.id,
        client_id=client.id,
    )
    db_session.add(mission)
    db_session.commit()

    inv = create_invoice_for_mission(mission.id, db_session)
    anchor_to_blockchain(inv, db_session)

    fl_list = api.get("/v1/invoices", headers=_headers(freelance))
    assert fl_list.status_code == 200
    assert len(fl_list.json()) == 1
    assert fl_list.json()[0]["mission_title"] == "Audit sécurité mobile"
    assert fl_list.json()[0]["has_proof"] is True

    cl_list = api.get("/v1/invoices", headers=_headers(client))
    assert cl_list.status_code == 200
    assert len(cl_list.json()) == 1

    st_list = api.get("/v1/invoices", headers=_headers(stranger))
    assert st_list.status_code == 200
    assert st_list.json() == []
    assert api.get(f"/v1/invoices/{inv.id}", headers=_headers(stranger)).status_code == 404  # R09 : comme une facture inexistante

    assert api.get(f"/v1/invoices/{inv.id}/pdf", headers=_headers(client)).status_code == 200
    assert api.get(f"/v1/invoices/{inv.id}/pdf", headers=_headers(stranger)).status_code == 404
