"""
MFA TOTP — génération, vérification, activation/désactivation.
Bibliothèque : pyotp  (RFC 6238, compatible Google Authenticator / Authy).
"""

import base64
import os

import pyotp

APP_NAME = "InvoicePay"


def generate_totp_secret() -> str:
    """Génère un secret Base32 aléatoire de 160 bits (20 octets)."""
    raw = os.urandom(20)
    return base64.b32encode(raw).decode()


def get_provisioning_uri(secret: str, email: str) -> str:
    """Retourne l'URI otpauth:// pour affichage en QR code."""
    totp = pyotp.TOTP(secret)
    return totp.provisioning_uri(name=email, issuer_name=APP_NAME)


def verify_totp(secret: str, code: str) -> bool:
    """
    Vérifie un code TOTP à 6 chiffres.
    valid_window=1 tolère ±30 secondes de dérive d'horloge.
    """
    totp = pyotp.TOTP(secret)
    return totp.verify(code, valid_window=1)
