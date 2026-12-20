"""
Service d'envoi d'emails — vérification de compte.

En mode TEST (smtp_user vide) : aucun email n'est envoyé,
le token est loggué dans la console pour les tests automatisés.

En mode PROD : envoi via Gmail SMTP avec TLS (port 587).
Le mot de passe est un App Password Gmail, jamais le vrai mot de passe.
"""

from __future__ import annotations

import logging
import smtplib
import uuid
from datetime import UTC, datetime, timedelta
from email.mime.multipart import MIMEMultipart
from email.mime.text import MIMEText

import jwt

from ..config import settings

logger = logging.getLogger(__name__)


# ---------------------------------------------------------------------------
# Token de vérification email (JWT dédié, type=email_verify)
# ---------------------------------------------------------------------------

def create_email_verify_token(user_id: uuid.UUID, email: str) -> str:
    """
    Génère un JWT signé valable EMAIL_VERIFY_TOKEN_EXPIRE_MINUTES minutes.
    Contient l'email pour détecter un changement d'adresse entre l'émission
    et la vérification.
    """
    now = datetime.now(UTC)
    payload = {
        "sub": str(user_id),
        "email": email,
        "type": "email_verify",
        "jti": uuid.uuid4().hex,
        "iat": now,
        "exp": now + timedelta(minutes=settings.email_verify_token_expire_minutes),
    }
    return jwt.encode(payload, settings.jwt_secret_key, algorithm=settings.jwt_algorithm)


def decode_email_verify_token(token: str) -> dict:
    """Vérifie et décode le token. Lève jwt.InvalidTokenError si invalide."""
    payload = jwt.decode(
        token,
        settings.jwt_secret_key,
        algorithms=[settings.jwt_algorithm],
        options={"require": ["exp", "sub", "iat"]},
    )
    if payload.get("type") != "email_verify":
        raise jwt.InvalidTokenError("mauvais type de token")
    return payload


# ---------------------------------------------------------------------------
# Construction du message HTML
# ---------------------------------------------------------------------------

def _build_email(to_email: str, verify_url: str) -> MIMEMultipart:
    msg = MIMEMultipart("alternative")
    msg["Subject"] = "InvoicePay — Vérifiez votre adresse email"
    msg["From"] = settings.email_from or settings.smtp_user
    msg["To"] = to_email

    text_body = f"""\
Bonjour,

Merci de vous être inscrit sur InvoicePay.

Cliquez sur le lien suivant pour vérifier votre adresse email :
{verify_url}

Ce lien est valable {settings.email_verify_token_expire_minutes} minutes.

Si vous n'avez pas créé de compte, ignorez cet email.

— L'équipe InvoicePay
"""

    html_body = f"""\
<!DOCTYPE html>
<html lang="fr">
<head><meta charset="UTF-8"></head>
<body style="font-family:Arial,sans-serif;max-width:600px;margin:auto;padding:20px;">
  <h2 style="color:#1a56db;">InvoicePay</h2>
  <p>Bonjour,</p>
  <p>Merci de vous être inscrit sur <strong>InvoicePay</strong>.</p>
  <p>Cliquez sur le bouton ci-dessous pour vérifier votre adresse email :</p>
  <p style="text-align:center;margin:30px 0;">
    <a href="{verify_url}"
       style="background:#1a56db;color:white;padding:14px 28px;
              border-radius:6px;text-decoration:none;font-weight:bold;">
      Vérifier mon email
    </a>
  </p>
  <p style="color:#666;font-size:13px;">
    Ce lien est valable <strong>{settings.email_verify_token_expire_minutes} minutes</strong>.<br>
    Si vous n'avez pas créé de compte, ignorez cet email.
  </p>
  <hr style="border:none;border-top:1px solid #eee;margin:20px 0;">
  <p style="color:#999;font-size:12px;">— L'équipe InvoicePay</p>
</body>
</html>
"""

    msg.attach(MIMEText(text_body, "plain", "utf-8"))
    msg.attach(MIMEText(html_body, "html", "utf-8"))
    return msg


# ---------------------------------------------------------------------------
# Envoi
# ---------------------------------------------------------------------------

def send_verification_email(user_id: uuid.UUID, email: str) -> str:
    """
    Génère le token, construit l'URL et envoie l'email.
    Retourne le token (utile pour les tests).

    Mode dégradé : si smtp_user est vide, logue le lien sans envoyer.
    """
    token = create_email_verify_token(user_id, email)
    verify_url = f"{settings.frontend_url}/auth/verify-email?token={token}"

    # Mode test / dev sans SMTP configuré
    if not settings.smtp_user:
        logger.warning(
            "[EMAIL - MODE DEV] Lien de vérification pour %s : %s",
            email,
            verify_url,
        )
        print(f"\n[DEV] Lien vérification email : {verify_url}\n")
        return token

    # Mode production — Gmail SMTP
    msg = _build_email(email, verify_url)
    try:
        with smtplib.SMTP(settings.smtp_host, settings.smtp_port, timeout=10) as server:
            server.ehlo()
            server.starttls()
            server.ehlo()
            server.login(settings.smtp_user, settings.smtp_password)
            server.sendmail(
                settings.email_from or settings.smtp_user,
                [email],
                msg.as_string(),
            )
        logger.info("[EMAIL] Vérification envoyée à %s", email)
    except smtplib.SMTPException as exc:
        # On logue l'erreur mais on ne bloque pas l'inscription
        logger.error("[EMAIL] Échec d'envoi à %s : %s", email, exc)

    return token


# ---------------------------------------------------------------------------
# Email reset mot de passe
# ---------------------------------------------------------------------------

def _build_reset_email(to_email: str, reset_url: str) -> MIMEMultipart:
    msg = MIMEMultipart("alternative")
    msg["Subject"] = "InvoicePay — Réinitialisation de votre mot de passe"
    msg["From"] = settings.email_from or settings.smtp_user
    msg["To"] = to_email

    text_body = f"""\
Bonjour,

Vous avez demandé la réinitialisation de votre mot de passe InvoicePay.

Cliquez sur le lien suivant :
{reset_url}

Ce lien est valable 30 minutes. Si vous n'avez pas fait cette demande, ignorez cet email.

— L'équipe InvoicePay
"""
    html_body = f"""\
<!DOCTYPE html>
<html lang="fr">
<head><meta charset="UTF-8"></head>
<body style="font-family:Arial,sans-serif;max-width:600px;margin:auto;padding:20px;background:#0F0E17;">
  <div style="background:#1A1927;border-radius:16px;padding:32px;border:1px solid rgba(108,99,255,0.3);">
    <h2 style="color:#6C63FF;">InvoicePay</h2>
    <h3 style="color:#F5F5F7;">Réinitialisation de mot de passe</h3>
    <p style="color:#B0AFBC;">Cliquez sur le bouton ci-dessous pour choisir un nouveau mot de passe.</p>
    <p style="text-align:center;margin:30px 0;">
      <a href="{reset_url}"
         style="background:linear-gradient(135deg,#6C63FF,#3B82F6);color:white;padding:14px 32px;
                border-radius:10px;text-decoration:none;font-weight:bold;font-size:15px;">
        Réinitialiser mon mot de passe
      </a>
    </p>
    <p style="color:#6B6A78;font-size:12px;">
      Lien valable <strong style="color:#B0AFBC;">30 minutes</strong>.<br>
      Si vous n'avez pas fait cette demande, ignorez cet email.
    </p>
    <hr style="border:none;border-top:1px solid rgba(255,255,255,0.08);margin:20px 0;">
    <p style="color:#6B6A78;font-size:11px;">— L'équipe InvoicePay</p>
  </div>
</body>
</html>
"""
    msg.attach(MIMEText(text_body, "plain", "utf-8"))
    msg.attach(MIMEText(html_body, "html", "utf-8"))
    return msg


def send_password_reset_email(user_id: uuid.UUID, email: str, token: str) -> str:
    """Envoie l'email de reset mot de passe. Mode dégradé si SMTP non configuré.
    Retourne le token (utile pour les tests automatisés)."""
    reset_url = f"{settings.frontend_url}/reset-password?token={token}"

    if not settings.smtp_user:
        logger.warning("[EMAIL - MODE DEV] SMTP non configuré, lien de réinitialisation non envoyé")
        print(f"\n[DEV] Lien reset password : {reset_url}\n")
        return token

    msg = _build_reset_email(email, reset_url)
    try:
        with smtplib.SMTP(settings.smtp_host, settings.smtp_port, timeout=10) as server:
            server.ehlo()
            server.starttls()
            server.ehlo()
            server.login(settings.smtp_user, settings.smtp_password)
            server.sendmail(
                settings.email_from or settings.smtp_user,
                [email],
                msg.as_string(),
            )
        logger.info("[EMAIL] Lien de réinitialisation envoyé à %s", email)
    except smtplib.SMTPException as exc:
        logger.error("[EMAIL] Échec reset email à %s : %s", email, exc)

    return token


# ---------------------------------------------------------------------------
# Email d'invitation membre (invitee pas encore inscrit)
# ---------------------------------------------------------------------------

def _build_invitation_email(
    to_email: str, org_name: str, org_role: str, temp_password: str, login_url: str
) -> MIMEMultipart:
    msg = MIMEMultipart("alternative")
    msg["Subject"] = f"InvoicePay — Vous avez été invité à rejoindre {org_name}"
    msg["From"] = settings.email_from or settings.smtp_user
    msg["To"] = to_email

    role_label = {"manager": "Manager", "finance": "Finance"}.get(org_role, org_role)

    text_body = f"""\
Bonjour,

Vous avez été invité à rejoindre l'organisation « {org_name} » sur InvoicePay
avec le rôle : {role_label}.

Un compte a été créé automatiquement pour vous :
  Email    : {to_email}
  Mot de passe temporaire : {temp_password}

Connectez-vous et changez votre mot de passe dès votre première connexion :
{login_url}

— L'équipe InvoicePay
"""
    html_body = f"""\
<!DOCTYPE html>
<html lang="fr">
<head><meta charset="UTF-8"></head>
<body style="font-family:Arial,sans-serif;max-width:600px;margin:auto;padding:20px;background:#0F0E17;">
  <div style="background:#1A1927;border-radius:16px;padding:32px;border:1px solid rgba(108,99,255,0.3);">
    <h2 style="color:#6C63FF;">InvoicePay</h2>
    <h3 style="color:#F5F5F7;">Vous avez été invité !</h3>
    <p style="color:#B0AFBC;">
      Vous avez été ajouté à l'organisation
      <strong style="color:#F5F5F7;">{org_name}</strong>
      en tant que <strong style="color:#6C63FF;">{role_label}</strong>.
    </p>
    <p style="color:#B0AFBC;">
      Un compte a été créé pour vous :<br>
      <strong>Email :</strong> {to_email}<br>
      <strong>Mot de passe temporaire :</strong>
      <code style="background:#2a2940;padding:2px 8px;border-radius:4px;">{temp_password}</code>
    </p>
    <p style="text-align:center;margin:30px 0;">
      <a href="{login_url}"
         style="background:linear-gradient(135deg,#6C63FF,#3B82F6);color:white;padding:14px 32px;
                border-radius:10px;text-decoration:none;font-weight:bold;font-size:15px;">
        Se connecter et changer mon mot de passe
      </a>
    </p>
    <p style="color:#6B6A78;font-size:12px;">
      Pensez à changer votre mot de passe dès la première connexion
      (Profil → Sécurité → Change Password).
    </p>
    <hr style="border:none;border-top:1px solid rgba(255,255,255,0.08);">
    <p style="color:#6B6A78;font-size:11px;">— L'équipe InvoicePay</p>
  </div>
</body>
</html>
"""
    msg.attach(MIMEText(text_body, "plain", "utf-8"))
    msg.attach(MIMEText(html_body, "html", "utf-8"))
    return msg


def send_invitation_email(
    invitee_email: str,
    org_name: str,
    org_role: str,
    temp_password: str,
) -> None:
    """
    Envoie l'email d'invitation à un nouveau membre.
    Mode dégradé : si SMTP non configuré, affiche les identifiants dans la console.
    """
    login_url = settings.frontend_url

    if not settings.smtp_user:
        logger.warning(
            "[EMAIL - MODE DEV] Invitation pour %s dans '%s' (rôle : %s) | mdp tmp : %s",
            invitee_email, org_name, org_role, temp_password,
        )
        print(
            f"\n[DEV] INVITATION\n"
            f"  Email            : {invitee_email}\n"
            f"  Organisation     : {org_name}\n"
            f"  Rôle             : {org_role}\n"
            f"  Mot de passe tmp : {temp_password}\n"
            f"  Lien connexion   : {login_url}\n"
        )
        return

    msg = _build_invitation_email(
        invitee_email, org_name, org_role, temp_password, login_url
    )
    try:
        with smtplib.SMTP(settings.smtp_host, settings.smtp_port, timeout=10) as server:
            server.ehlo()
            server.starttls()
            server.ehlo()
            server.login(settings.smtp_user, settings.smtp_password)
            server.sendmail(
                settings.email_from or settings.smtp_user,
                [invitee_email],
                msg.as_string(),
            )
        logger.info("[EMAIL] Invitation envoyée à %s", invitee_email)
    except smtplib.SMTPException as exc:
        logger.error("[EMAIL] Échec invitation à %s : %s", invitee_email, exc)

