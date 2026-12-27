"""Table payments (P4) : les regles de securite tiennent au niveau de la base."""

import uuid
from decimal import Decimal

import pytest
from sqlalchemy import inspect
from sqlalchemy.exc import IntegrityError

from backend.app.database import Base, SessionLocal, engine
from backend.app.payments.models import PAYMENT_PENDING, Payment


@pytest.fixture
def db():
    """Session sur une base vide, sans passer par l'API."""
    Base.metadata.drop_all(bind=engine)
    Base.metadata.create_all(bind=engine)
    session = SessionLocal()
    yield session
    session.close()


def _payment(**overrides) -> Payment:
    values = {
        "mission_id": uuid.uuid4(),
        "amount": Decimal("150.00"),
        "currency": "EUR",
        "idempotency_key": uuid.uuid4().hex,
        "created_by_id": uuid.uuid4(),
    }
    values.update(overrides)
    return Payment(**values)


def test_table_payments_creee():
    Base.metadata.create_all(bind=engine)
    columns = {c["name"] for c in inspect(engine).get_columns("payments")}
    assert {
        "mission_id",
        "amount",
        "currency",
        "status",
        "idempotency_key",
        "paypal_order_id",
        "fraud_score",
    } <= columns


def test_paiement_valide_enregistre(db):
    db.add(_payment())
    db.commit()
    saved = db.query(Payment).one()
    assert saved.status == PAYMENT_PENDING
    assert saved.amount == Decimal("150.00")


@pytest.mark.parametrize("amount", ["0", "-10"])
def test_montant_nul_ou_negatif_refuse(db, amount):
    db.add(_payment(amount=Decimal(amount)))
    with pytest.raises(IntegrityError):
        db.commit()


def test_meme_cle_idempotence_refusee(db):
    db.add(_payment(idempotency_key="cle-unique"))
    db.commit()
    db.add(_payment(idempotency_key="cle-unique"))
    with pytest.raises(IntegrityError):
        db.commit()


def test_meme_commande_paypal_refusee(db):
    db.add(_payment(paypal_order_id="ORDER-1"))
    db.commit()
    db.add(_payment(paypal_order_id="ORDER-1"))
    with pytest.raises(IntegrityError):
        db.commit()


def test_un_seul_paiement_ouvert_par_mission(db):
    mission_id = uuid.uuid4()
    db.add(_payment(mission_id=mission_id, status="failed"))
    db.add(_payment(mission_id=mission_id))  # un echec ne bloque pas un nouvel essai
    db.commit()
    db.add(_payment(mission_id=mission_id))
    with pytest.raises(IntegrityError):
        db.commit()


@pytest.mark.parametrize(
    "overrides", [{"status": "paid-by-hacker"}, {"fraud_score": 101}]
)
def test_statut_ou_score_invalide_refuse(db, overrides):
    db.add(_payment(**overrides))
    with pytest.raises(IntegrityError):
        db.commit()
