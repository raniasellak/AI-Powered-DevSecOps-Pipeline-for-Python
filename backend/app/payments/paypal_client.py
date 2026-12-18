"""Appels a l'API REST PayPal (Orders v2), isoles ici pour etre remplaces
par un faux PayPal dans les tests.

Les identifiants viennent de .env (settings) et ne sont jamais journalises.
"""

from dataclasses import dataclass
from decimal import Decimal

import httpx

from ..config import settings

TIMEOUT_SECONDS = 10
# Lien ou le payeur valide la commande ; le nom depend de la requete
APPROVE_RELS = ("approve", "payer-action")


class PayPalError(Exception):
    """PayPal injoignable ou reponse inattendue (detail jamais renvoye au client)."""


@dataclass
class PayPalOrder:
    id: str
    approve_url: str


def _access_token(client: httpx.Client) -> str:
    if not settings.paypal_client_id or not settings.paypal_client_secret:
        raise PayPalError("Identifiants PayPal absents de .env")
    response = client.post(
        "/v1/oauth2/token",
        auth=(settings.paypal_client_id, settings.paypal_client_secret),
        data={"grant_type": "client_credentials"},
    )
    if response.status_code != 200:
        raise PayPalError(f"Jeton PayPal refuse ({response.status_code})")
    return response.json()["access_token"]


def create_order(
    *, amount: Decimal, currency: str, reference: str, request_id: str
) -> PayPalOrder:
    """Cree une commande PayPal a capturer apres validation du payeur.

    request_id part dans l'en-tete PayPal-Request-Id : PayPal renvoie la meme
    commande si la requete est rejouee avec la meme valeur.
    """
    body = {
        "intent": "CAPTURE",
        "purchase_units": [
            {
                "reference_id": reference,
                "custom_id": reference,
                "amount": {"currency_code": currency, "value": f"{amount:.2f}"},
            }
        ],
        "payment_source": {
            "paypal": {
                "experience_context": {
                    "return_url": settings.payment_return_url,
                    "cancel_url": settings.payment_cancel_url,
                    "user_action": "PAY_NOW",
                }
            }
        },
    }
    try:
        with httpx.Client(
            base_url=settings.paypal_base_url, timeout=TIMEOUT_SECONDS
        ) as client:
            token = _access_token(client)
            response = client.post(
                "/v2/checkout/orders",
                json=body,
                headers={
                    "Authorization": f"Bearer {token}",
                    "PayPal-Request-Id": request_id,
                },
            )
    except httpx.HTTPError as exc:
        raise PayPalError("PayPal injoignable") from exc

    if response.status_code not in (200, 201):
        raise PayPalError(f"Commande PayPal refusee ({response.status_code})")
    data = response.json()
    approve_url = next(
        (
            link["href"]
            for link in data.get("links", [])
            if link.get("rel") in APPROVE_RELS
        ),
        None,
    )
    if not data.get("id") or approve_url is None:
        raise PayPalError("Reponse PayPal sans commande ni lien de validation")
    return PayPalOrder(id=data["id"], approve_url=approve_url)
