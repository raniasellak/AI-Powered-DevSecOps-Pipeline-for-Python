"""Recu de paiement (EF-30) envoye aux deux parties : le freelance paye et
le cote payeur (membre finance qui a paye, et le client de la mission).

- envoye seulement apres l'encaissement confirme par le webhook signe, et
  apres le commit : jamais de recu pour un paiement non enregistre ;
- envoye en tache de fond : un serveur mail lent ne retarde pas la reponse
  a PayPal ;
- aucune donnee de carte : PayPal ne nous en transmet jamais ;
- sans SMTP configure (dev, tests), le recu est seulement journalise.
"""

import uuid

from ..auth.models import User
from ..database import SessionLocal
from ..invoices.models import Invoice
from ..missions.models import Mission
from . import mailer, models


def _deliver(to_email: str, subject: str, body: str) -> None:
    mailer.send_email(to_email, subject, body)


def build_receipts(db, payment_id: uuid.UUID) -> list[tuple[str, str, str]]:
    """Retourne (destinataire, sujet, texte) pour chaque partie."""
    payment = db.get(models.Payment, payment_id)
    if payment is None or payment.status != models.PAYMENT_CAPTURED:
        return []
    mission = db.get(Mission, payment.mission_id)
    invoice = db.query(Invoice).filter(Invoice.mission_id == mission.id).first()
    number = invoice.number if invoice else "-"
    date = (
        payment.captured_at.strftime("%d/%m/%Y %H:%M") if payment.captured_at else "-"
    )
    lines = [
        f"Facture : {number}",
        f"Mission : {mission.title}",
        f"Montant : {payment.amount} {payment.currency}",
        f"Date de l'encaissement : {date} (UTC)",
        f"Reference PayPal : {payment.paypal_order_id or '-'}",
    ]
    subject = f"InvoicePay - Recu de paiement {number}"

    freelance = db.get(User, mission.freelance_id)
    payer_ids = dict.fromkeys([payment.created_by_id, mission.client_id])
    payers = [db.get(User, uid) for uid in payer_ids if uid != mission.freelance_id]

    receipts = []
    if freelance is not None:
        body = "\n".join(["Bonjour,", "", "Vous avez ete paye.", "", *lines])
        receipts.append((freelance.email, subject, body))
    for user in payers:
        if user is not None:
            body = "\n".join(
                ["Bonjour,", "", "Votre paiement a ete encaisse.", "", *lines]
            )
            receipts.append((user.email, subject, body))
    return receipts


def send_receipts(payment_id: uuid.UUID) -> None:
    """Tache de fond lancee par le webhook apres le commit."""
    with SessionLocal() as db:
        for to_email, subject, body in build_receipts(db, payment_id):
            _deliver(to_email, subject, body)
