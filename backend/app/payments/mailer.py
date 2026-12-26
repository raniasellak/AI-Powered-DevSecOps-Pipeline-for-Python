"""Envoi d'un email texte (recu, notifications P4).

Sans SMTP configure (dev, tests), le message est seulement journalise.
Un echec d'envoi est journalise et ne remonte jamais : l'action metier
(paiement, modification) est deja enregistree.
"""

import logging
import smtplib
from email.mime.text import MIMEText

from ..config import settings

logger = logging.getLogger(__name__)


def send_email(to_email: str, subject: str, body: str) -> None:
    if not settings.smtp_user:
        logger.info("[EMAIL - MODE DEV] %s -> %s", subject, to_email)
        return
    msg = MIMEText(body, "plain", "utf-8")
    msg["Subject"] = subject
    msg["From"] = settings.email_from or settings.smtp_user
    msg["To"] = to_email
    try:
        with smtplib.SMTP(settings.smtp_host, settings.smtp_port, timeout=10) as server:
            server.starttls()
            server.login(settings.smtp_user, settings.smtp_password)
            server.sendmail(msg["From"], [to_email], msg.as_string())
    except (smtplib.SMTPException, OSError) as exc:
        logger.error("[EMAIL] Echec d'envoi a %s : %s", to_email, exc)
