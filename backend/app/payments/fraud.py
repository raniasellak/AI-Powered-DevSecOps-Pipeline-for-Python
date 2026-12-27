"""Score de fraude d'un paiement (module P4).

Regles simples et explicables, de 0 a 100. Un score eleve declenche une
alerte (journal + compteur Prometheus pour Grafana) mais ne bloque jamais :
un humain de la finance decide.
"""

import logging
from dataclasses import dataclass, field
from datetime import UTC, datetime, timedelta
from decimal import Decimal

from prometheus_client import Counter
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from ..config import settings
from ..missions.models import Mission
from . import models

logger = logging.getLogger(__name__)

FRAUD_ALERTS = Counter(
    "invoicepay_payment_fraud_alerts_total",
    "Paiements dont le score de fraude depasse le seuil d'alerte",
)

# Montant tres au-dessus des habitudes de l'entreprise
UNUSUAL_FACTOR = 3
MIN_HISTORY = 3  # paiements encaisses necessaires pour parler d'habitude
# Beaucoup de paiements lances en peu de temps
BURST_WINDOW = timedelta(minutes=10)
BURST_COUNT = 3
# Montant juste sous le seuil de double validation (contournement des 4 yeux)
NEAR_THRESHOLD_RATIO = Decimal("0.9")

POINTS = {
    "montant_inhabituel": 30,
    "rafale_de_paiements": 25,
    "juste_sous_le_seuil": 25,
    "premier_paiement_au_freelance": 20,
}


@dataclass
class FraudResult:
    score: int = 0
    reasons: list[str] = field(default_factory=list)

    def add(self, reason: str) -> None:
        self.score = min(100, self.score + POINTS[reason])
        self.reasons.append(reason)


def _org_payments(mission: Mission):
    """Paiements des autres missions de la meme entreprise."""
    return (
        select(models.Payment)
        .join(Mission, Mission.id == models.Payment.mission_id)
        .where(
            Mission.organization_id == mission.organization_id,
            Mission.id != mission.id,
        )
    )


def score_payment(db: Session, mission: Mission) -> FraudResult:
    result = FraudResult()
    captured = _org_payments(mission).where(
        models.Payment.status == models.PAYMENT_CAPTURED
    )

    # Montants des missions (HT, en MAD) : meme unite que mission.amount, alors
    # que Payment.amount est le TTC converti en devise PayPal
    amounts = db.scalars(captured.with_only_columns(Mission.amount)).all()
    if len(amounts) >= MIN_HISTORY:
        average = sum(amounts) / len(amounts)
        if mission.amount >= UNUSUAL_FACTOR * average:
            result.add("montant_inhabituel")

    since = datetime.now(UTC) - BURST_WINDOW
    recent = db.scalar(
        _org_payments(mission)
        .where(models.Payment.created_at >= since)
        .with_only_columns(func.count())
    )
    if recent >= BURST_COUNT:
        result.add("rafale_de_paiements")

    threshold = settings.payment_double_validation_threshold
    if threshold * NEAR_THRESHOLD_RATIO <= mission.amount < threshold:
        result.add("juste_sous_le_seuil")

    already_paid = db.scalar(
        captured.where(Mission.freelance_id == mission.freelance_id).with_only_columns(
            func.count()
        )
    )
    if not already_paid:
        result.add("premier_paiement_au_freelance")
    return result


def apply_score(db: Session, mission: Mission, payment: models.Payment) -> None:
    """Enregistre le score sur le paiement et alerte si besoin (jamais bloquant)."""
    result = score_payment(db, mission)
    payment.fraud_score = result.score
    payment.fraud_reasons = ",".join(result.reasons) or None
    if result.score >= settings.fraud_alert_threshold:
        FRAUD_ALERTS.inc()
        logger.warning(
            "Alerte fraude : mission %s, score %s (%s)",
            mission.id,
            result.score,
            payment.fraud_reasons,
        )
