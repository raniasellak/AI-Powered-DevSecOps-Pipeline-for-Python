"""Appels a l'API REST PayPal (Orders v2), isoles ici pour etre remplaces
par un faux PayPal dans les tests.

Les identifiants viennent de .env (settings) et ne sont jamais journalises.
"""

import json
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


def _send(method: str, path: str, **kwargs) -> httpx.Response:
    """Requete authentifiee vers PayPal ; reseau en panne -> PayPalError."""
    headers = kwargs.pop("headers", {})
    try:
        with httpx.Client(
            base_url=settings.paypal_base_url, timeout=TIMEOUT_SECONDS
        ) as client:
            token = _access_token(client)
            return client.request(
                method,
                path,
                headers={"Authorization": f"Bearer {token}", **headers},
                **kwargs,
            )
    except httpx.HTTPError as exc:
        raise PayPalError("PayPal injoignable") from exc


def _post(path: str, **kwargs) -> httpx.Response:
    return _send("POST", path, **kwargs)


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
                    # Page de connexion PayPal d'abord (sinon formulaire carte invite)
                    "landing_page": "LOGIN",
                }
            }
        },
    }
    response = _post(
        "/v2/checkout/orders", json=body, headers={"PayPal-Request-Id": request_id}
    )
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


def capture_order(*, order_id: str, request_id: str) -> None:
    """Encaisse une commande validee par le payeur.

    La confirmation finale arrive ensuite par le webhook PAYMENT.CAPTURE.COMPLETED.
    """
    response = _post(
        f"/v2/checkout/orders/{order_id}/capture",
        json={},
        headers={"PayPal-Request-Id": request_id},
    )
    if response.status_code not in (200, 201):
        raise PayPalError(f"Capture PayPal refusee ({response.status_code})")


def get_order_status(*, order_id: str) -> str | None:
    """Etat d'une commande (CREATED, APPROVED, COMPLETED, VOIDED...).

    None si PayPal ne la connait plus : une commande non validee expire.
    """
    response = _send("GET", f"/v2/checkout/orders/{order_id}")
    if response.status_code == 404:
        return None
    if response.status_code != 200:
        raise PayPalError(f"Lecture de commande refusee ({response.status_code})")
    return response.json().get("status")


# En-tetes ajoutes par PayPal a chaque webhook -> champs de la verification
WEBHOOK_HEADERS = {
    "auth_algo": "paypal-auth-algo",
    "cert_url": "paypal-cert-url",
    "transmission_id": "paypal-transmission-id",
    "transmission_sig": "paypal-transmission-sig",
    "transmission_time": "paypal-transmission-time",
}


def verify_webhook(*, headers: dict[str, str], raw_body: bytes) -> bool:
    """Demande a PayPal si la signature du webhook est authentique.

    L'evenement est renvoye octet pour octet : le re-serialiser apres
    json.loads peut faire echouer la verification (doc PayPal).
    """
    if not settings.paypal_webhook_id:
        raise PayPalError("PAYPAL_WEBHOOK_ID absent de .env")
    fields = {name: headers[header] for name, header in WEBHOOK_HEADERS.items()}
    fields["webhook_id"] = settings.paypal_webhook_id
    body = json.dumps(fields)[:-1].encode() + b', "webhook_event": ' + raw_body + b"}"
    response = _post(
        "/v1/notifications/verify-webhook-signature",
        content=body,
        headers={"Content-Type": "application/json"},
    )
    if response.status_code != 200:
        raise PayPalError(f"Verification PayPal impossible ({response.status_code})")
    return response.json().get("verification_status") == "SUCCESS"
