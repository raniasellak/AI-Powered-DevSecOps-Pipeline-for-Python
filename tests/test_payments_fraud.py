"""Score de fraude (P4) : chaque regle, l'alerte, et jamais de blocage."""

import logging
import uuid
from datetime import UTC, datetime, timedelta
from decimal import Decimal

import pytest

from backend.app.auth.models import Organisation, User
from backend.app.database import SessionLocal
from backend.app.missions.models import MISSION_CONFIRMED, Mission
from backend.app.payments import fraud
from backend.app.payments.models import PAYMENT_CAPTURED, PAYMENT_PENDING, Payment

LONG_AGO = datetime.now(UTC) - timedelta(days=2)


@pytest.fixture
def db(client):
    """Entreprises A et B, un freelance deja paye 3 fois 1000.00 par A."""
    with SessionLocal() as session:
        manager = User(email="m@a.com", password_hash="non-utilise", role="entreprise")
        freelance = User(email="f@x.com", password_hash="non-utilise", role="freelance")
        session.add_all([manager, freelance])
        session.flush()
        org_a = Organisation(name="A", owner_id=manager.id)
        org_b = Organisation(name="B", owner_id=manager.id)
        session.add_all([org_a, org_b])
        session.flush()
        session.info.update(org_a=org_a, org_b=org_b, user=manager, freelance=freelance)
        for _ in range(3):
            _payment(session, _mission(session, Decimal(1000)))
        session.commit()
        yield session


def _mission(db, amount, org=None, freelance=None) -> Mission:
    mission = Mission(
        title="m",
        amount=amount,
        freelance_id=(freelance or db.info["freelance"]).id,
        client_id=db.info["user"].id,
        organization_id=(org or db.info["org_a"]).id,
        status=MISSION_CONFIRMED,
    )
    db.add(mission)
    db.flush()
    return mission


def _payment(db, mission, status=PAYMENT_CAPTURED, created_at=LONG_AGO):
    db.add(
        Payment(
            mission_id=mission.id,
            amount=mission.amount,
            currency="EUR",
            status=status,
            idempotency_key=uuid.uuid4().hex,
            created_by_id=db.info["user"].id,
            created_at=created_at,
        )
    )
    db.flush()


def _new_freelance(db) -> User:
    user = User(email=f"{uuid.uuid4()}@x.com", password_hash="n", role="freelance")
    db.add(user)
    db.flush()
    return user


# --- Chaque regle --------------------------------------------------------


def test_paiement_habituel_score_zero(db):
    result = fraud.score_payment(db, _mission(db, Decimal(1200)))
    assert result.score == 0
    assert result.reasons == []


def test_premier_paiement_au_freelance(db):
    mission = _mission(db, Decimal(1200), freelance=_new_freelance(db))
    result = fraud.score_payment(db, mission)
    assert result.reasons == ["premier_paiement_au_freelance"]
    assert result.score == 20


def test_montant_inhabituel(db):
    # 3000 = 3 x la moyenne de 1000
    result = fraud.score_payment(db, _mission(db, Decimal(3000)))
    assert result.reasons == ["montant_inhabituel"]


def test_habitude_comparee_en_mad_pas_en_euros(db):
    # Les paiements passes sont enregistres en EUR (TTC converti, ici ~111 EUR
    # pour 1000 MAD HT) : la comparaison doit se faire sur les missions (MAD)
    db.query(Payment).update({"amount": Decimal("111.12")})
    db.flush()
    result = fraud.score_payment(db, _mission(db, Decimal(1000)))
    assert "montant_inhabituel" not in result.reasons
    result = fraud.score_payment(db, _mission(db, Decimal(3000)))
    assert "montant_inhabituel" in result.reasons


def test_pas_d_habitude_sans_historique(db):
    mission = _mission(db, Decimal(5000), org=db.info["org_b"])
    assert "montant_inhabituel" not in fraud.score_payment(db, mission).reasons


@pytest.mark.parametrize("minutes, expected", [(1, True), (60, False)])
def test_rafale_de_paiements(db, minutes, expected):
    sent = datetime.now(UTC) - timedelta(minutes=minutes)
    for _ in range(3):
        _payment(db, _mission(db, Decimal(100)), PAYMENT_PENDING, sent)
    reasons = fraud.score_payment(db, _mission(db, Decimal(1200))).reasons
    assert ("rafale_de_paiements" in reasons) is expected


def test_rafale_d_une_autre_entreprise_ignoree(db):
    now = datetime.now(UTC)
    for _ in range(3):
        mission = _mission(db, Decimal(100), org=db.info["org_b"])
        _payment(db, mission, PAYMENT_PENDING, now)
    assert fraud.score_payment(db, _mission(db, Decimal(1200))).score == 0


@pytest.mark.parametrize(
    "amount, expected", [(9000, True), (9999, True), (10000, False), (8999, False)]
)
def test_juste_sous_le_seuil_de_double_validation(db, amount, expected):
    reasons = fraud.score_payment(db, _mission(db, Decimal(amount))).reasons
    assert ("juste_sous_le_seuil" in reasons) is expected


# --- Score total et alerte -----------------------------------------------


def test_toutes_les_regles_score_plafonne_a_100(db):
    for _ in range(3):
        _payment(db, _mission(db, Decimal(100)), PAYMENT_PENDING, datetime.now(UTC))
    # 9500 : >= 3 x la moyenne (1000 encaisses), sous le seuil, freelance nouveau
    mission = _mission(db, Decimal(9500), freelance=_new_freelance(db))
    result = fraud.score_payment(db, mission)
    assert len(result.reasons) == 4
    assert result.score == 100


def test_score_eleve_alerte_journal_et_compteur(db, caplog):
    before = fraud.FRAUD_ALERTS._value.get()
    mission = _mission(db, Decimal(9500), freelance=_new_freelance(db))
    payment = Payment(amount=mission.amount)
    with caplog.at_level(logging.WARNING, logger=fraud.__name__):
        fraud.apply_score(db, mission, payment)
    # 30 + 25 + 20 = 75 >= 50
    assert payment.fraud_score == 75
    assert payment.fraud_reasons == (
        "montant_inhabituel,juste_sous_le_seuil,premier_paiement_au_freelance"
    )
    assert fraud.FRAUD_ALERTS._value.get() == before + 1
    assert "Alerte fraude" in caplog.text


def test_score_faible_pas_d_alerte(db):
    before = fraud.FRAUD_ALERTS._value.get()
    mission = _mission(db, Decimal(1200), freelance=_new_freelance(db))
    payment = Payment(amount=mission.amount)
    fraud.apply_score(db, mission, payment)
    assert payment.fraud_score == 20
    assert fraud.FRAUD_ALERTS._value.get() == before
