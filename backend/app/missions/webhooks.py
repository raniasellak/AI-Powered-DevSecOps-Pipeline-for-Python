"""Notification signee envoyee quand une mission change de statut."""

import hashlib
import hmac
import json

from ..config import settings


def sign(payload: dict) -> str:
    """Signature HMAC-SHA256 du corps JSON, envoyee dans l'en-tete X-Signature.

    La cle vient de la configuration (variable MISSIONS_WEBHOOK_SECRET), jamais du code.
    """
    if not settings.missions_webhook_secret:
        raise RuntimeError("MISSIONS_WEBHOOK_SECRET n'est pas configure")
    body = json.dumps(payload, sort_keys=True, default=str).encode()
    key = settings.missions_webhook_secret.encode()
    return hmac.new(key, body, hashlib.sha256).hexdigest()
