from datetime import UTC, datetime

import jwt
from fastapi import APIRouter, Depends, HTTPException, Query, Request, status
from fastapi.security import OAuth2PasswordRequestForm
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from ..database import get_db
from ..metrics import (
    LOGIN_COUNTER,
    LOGIN_FAILURE_COUNTER,
    MFA_EVENTS,
    SUSPICIOUS_LOGINS,
    TOKEN_ISSUES,
)
from . import models, schemas
from .deps import get_current_user, require_roles
from .email import (
    decode_email_verify_token,
    send_password_reset_email,
    send_verification_email,
)
from .mfa import generate_totp_secret, get_provisioning_uri, verify_totp
from .refresh import (
    issue_refresh_token,
    revoke_all_user_refresh_tokens,
    revoke_refresh_family,
    rotate_refresh_token,
)
from .security import (
    DUMMY_HASH,
    create_access_token,
    create_password_reset_token,
    create_temp_mfa_token,
    decode_temp_mfa_token,
    hash_password,
    password_fingerprint,
    verify_password,
)

router = APIRouter(prefix="/auth", tags=["auth"])


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

def _log_event(
    db: Session,
    *,
    email: str,
    success: bool,
    user_id=None,
    ip: str | None = None,
    ua: str | None = None,
    reason: str | None = None,
) -> None:
    """Insère une entrée dans le journal des connexions (append-only)."""
    db.add(
        models.LoginEvent(
            user_id=user_id,
            email_attempted=email,
            success=success,
            ip_address=ip,
            user_agent=ua,
            failure_reason=reason,
        )
    )


def _get_request_meta(request: Request) -> tuple[str | None, str | None]:
    ip = request.client.host if request.client else None
    ua = request.headers.get("user-agent")
    return ip, ua


# ---------------------------------------------------------------------------
# Inscription
# ---------------------------------------------------------------------------

@router.post("/register", response_model=schemas.UserRead, status_code=status.HTTP_201_CREATED)
def register(data: schemas.UserCreate, db: Session = Depends(get_db)):
    email = data.email.lower()
    exists = db.scalar(select(models.User).where(models.User.email == email))
    if exists:
        raise HTTPException(status.HTTP_409_CONFLICT, "Inscription impossible.")

    user = models.User(
        email=email,
        password_hash=hash_password(data.password),
        role=data.role,
    )
    db.add(user)
    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        raise HTTPException(status.HTTP_409_CONFLICT, "Inscription impossible.")
    db.refresh(user)

    # Envoi email de vérification (async-safe : logue si SMTP non configuré)
    send_verification_email(user.id, user.email)

    return user


# ---------------------------------------------------------------------------
# Connexion (premier facteur)
# ---------------------------------------------------------------------------

@router.post("/login", response_model=schemas.Token)
def login(
    request: Request,
    form: OAuth2PasswordRequestForm = Depends(),
    db: Session = Depends(get_db),
):
    email = form.username.lower()
    ip, ua = _get_request_meta(request)
    user = db.scalar(select(models.User).where(models.User.email == email))

    password_hash = user.password_hash if user else DUMMY_HASH
    password_ok = len(form.password) <= 128 and verify_password(form.password, password_hash)

    if user is None or not password_ok or not user.is_active:
        reason = "unknown_email" if user is None else "bad_credentials"
        _log_event(db, email=email, success=False, ip=ip, ua=ua, reason=reason)
        LOGIN_COUNTER.labels(result="failure").inc()
        LOGIN_FAILURE_COUNTER.labels(reason=reason).inc()

        # Détection force brute : > 5 échecs récents sur cet email → alerte
        from datetime import timedelta

        from sqlalchemy import func
        window = datetime.now(UTC) - timedelta(minutes=10)
        recent_failures = db.scalar(
            select(func.count(models.LoginEvent.id)).where(
                models.LoginEvent.email_attempted == email,
                models.LoginEvent.success.is_(False),
                models.LoginEvent.created_at >= window,
            )
        ) or 0
        if recent_failures >= 5:
            SUSPICIOUS_LOGINS.inc()

        db.commit()
        raise HTTPException(
            status.HTTP_401_UNAUTHORIZED,
            "Identifiants invalides.",
            headers={"WWW-Authenticate": "Bearer"},
        )

    # Si MFA activé : jeton intermédiaire, pas encore d'accès complet
    if user.totp_enabled:
        temp = create_temp_mfa_token(user.id)
        _log_event(db, email=email, success=False, user_id=user.id, ip=ip, ua=ua, reason="mfa_pending")
        LOGIN_COUNTER.labels(result="mfa_pending").inc()
        LOGIN_FAILURE_COUNTER.labels(reason="mfa_pending").inc()
        db.commit()
        return schemas.Token(
            access_token=temp,
            refresh_token="",  # nosec B106
            mfa_required=True,
        )

    refresh = issue_refresh_token(db, user.id)
    _log_event(db, email=email, success=True, user_id=user.id, ip=ip, ua=ua)
    LOGIN_COUNTER.labels(result="success").inc()
    TOKEN_ISSUES.inc()
    db.commit()
    return schemas.Token(
        access_token=create_access_token(user.id, user.role),
        refresh_token=refresh,
    )


# ---------------------------------------------------------------------------
# Second facteur MFA
# ---------------------------------------------------------------------------

@router.post("/mfa/validate", response_model=schemas.Token)
def mfa_validate(
    request: Request,
    data: schemas.MFALoginRequest,
    db: Session = Depends(get_db),
):
    ip, ua = _get_request_meta(request)
    try:
        payload = decode_temp_mfa_token(data.temp_token)
    except jwt.InvalidTokenError:
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Jeton MFA invalide ou expiré.")

    import uuid as _uuid
    user = db.get(models.User, _uuid.UUID(payload["sub"]))
    if user is None or not user.is_active or not user.totp_enabled or not user.totp_secret:
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Authentification invalide.")

    if not verify_totp(user.totp_secret, data.code):
        _log_event(db, email=user.email, success=False, user_id=user.id, ip=ip, ua=ua, reason="bad_totp")
        LOGIN_FAILURE_COUNTER.labels(reason="bad_totp").inc()
        db.commit()
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Code TOTP invalide.")

    refresh = issue_refresh_token(db, user.id)
    _log_event(db, email=user.email, success=True, user_id=user.id, ip=ip, ua=ua)
    LOGIN_COUNTER.labels(result="success").inc()
    MFA_EVENTS.labels(event="validated").inc()
    TOKEN_ISSUES.inc()
    db.commit()
    return schemas.Token(
        access_token=create_access_token(user.id, user.role),
        refresh_token=refresh,
    )


# ---------------------------------------------------------------------------
# Configuration MFA (activation)
# ---------------------------------------------------------------------------

@router.post("/mfa/setup", response_model=schemas.MFASetupResponse)
def mfa_setup(
    user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Génère un secret TOTP et retourne l'URI pour le QR code.
    L'activation est confirmée par /auth/mfa/confirm."""
    if user.totp_enabled:
        raise HTTPException(status.HTTP_409_CONFLICT, "MFA déjà activé.")
    secret = generate_totp_secret()
    user.totp_secret = secret
    db.commit()
    return schemas.MFASetupResponse(
        provisioning_uri=get_provisioning_uri(secret, user.email),
        secret=secret,
    )


@router.post("/mfa/confirm", status_code=status.HTTP_204_NO_CONTENT)
def mfa_confirm(
    data: schemas.MFAVerifyRequest,
    user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Confirme l'activation MFA en validant le premier code TOTP."""
    if user.totp_enabled:
        raise HTTPException(status.HTTP_409_CONFLICT, "MFA déjà activé.")
    if not user.totp_secret:
        raise HTTPException(status.HTTP_400_BAD_REQUEST, "Lancez d'abord /auth/mfa/setup.")
    if not verify_totp(user.totp_secret, data.code):
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Code TOTP invalide.")
    user.totp_enabled = True
    db.commit()
    MFA_EVENTS.labels(event="confirm").inc()


@router.delete("/mfa/disable", status_code=status.HTTP_204_NO_CONTENT)
def mfa_disable(
    data: schemas.MFAVerifyRequest,
    user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Désactive MFA après vérification d'un code valide."""
    if not user.totp_enabled or not user.totp_secret:
        raise HTTPException(status.HTTP_400_BAD_REQUEST, "MFA non activé.")
    if not verify_totp(user.totp_secret, data.code):
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Code TOTP invalide.")
    user.totp_enabled = False
    user.totp_secret = None
    db.commit()
    MFA_EVENTS.labels(event="disable").inc()


# ---------------------------------------------------------------------------
# Refresh / Logout
# ---------------------------------------------------------------------------

@router.post("/refresh", response_model=schemas.Token)
def refresh(data: schemas.RefreshRequest, db: Session = Depends(get_db)):
    result = rotate_refresh_token(db, data.refresh_token)
    if result is None:
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Jeton de rafraîchissement invalide.")
    user_id, new_refresh = result
    user = db.get(models.User, user_id)
    if user is None or not user.is_active:
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Jeton de rafraîchissement invalide.")
    return schemas.Token(
        access_token=create_access_token(user.id, user.role),
        refresh_token=new_refresh,
    )


@router.post("/logout", status_code=status.HTTP_204_NO_CONTENT)
def logout(data: schemas.RefreshRequest, db: Session = Depends(get_db)):
    revoke_refresh_family(db, data.refresh_token)


# ---------------------------------------------------------------------------
# Profil
# ---------------------------------------------------------------------------

@router.get("/me", response_model=schemas.UserRead)
def me(user: models.User = Depends(get_current_user)):
    return user


@router.patch("/me", response_model=schemas.UserRead)
def update_profile(
    data: schemas.UserUpdateProfile,
    user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """
    Mise à jour partielle du profil (nom affiché, bio, photo, lieu,
    compétences, tarif horaire). Une chaîne vide ("") efface le champ.
    """
    for field, value in data.model_dump(exclude_unset=True).items():
        if isinstance(value, str):
            value = value.strip() or None
        setattr(user, field, value)
    db.commit()
    db.refresh(user)
    return user


@router.get("/freelancers", response_model=list[schemas.FreelancerPublicRead])
def list_freelancers(
    q: str | None = Query(default=None, max_length=100),
    location: str | None = Query(default=None, max_length=120),
    limit: int = Query(default=50, ge=1, le=100),
    db: Session = Depends(get_db),
):
    """
    Liste publique des freelances inscrits (sans exposer d'email privé ni MFA).
    Filtre optionnel par mot-clé (q) sur le nom/bio/skills et par ville.
    """
    stmt = select(models.User).where(
        models.User.role == "freelance",
        models.User.is_active.is_(True),
    )
    if q:
        from sqlalchemy import or_
        kw = f"%{q.strip().lower()}%"
        stmt = stmt.where(
            or_(
                models.User.display_name.ilike(kw),
                models.User.bio.ilike(kw),
                models.User.skills.ilike(kw),
            )
        )
    if location:
        stmt = stmt.where(models.User.location.ilike(f"%{location.strip()}%"))
    stmt = stmt.order_by(models.User.created_at.desc()).limit(limit)
    rows = db.scalars(stmt).all()
    return [
        schemas.FreelancerPublicRead(
            id=u.id,
            display_name=(u.display_name or u.email.split("@")[0]),
            role=u.role,
            bio=u.bio,
            avatar_url=u.avatar_url,
            location=u.location,
            skills=u.skills,
            hourly_rate=u.hourly_rate,
            created_at=u.created_at,
        )
        for u in rows
    ]


# ---------------------------------------------------------------------------
# Admin
# ---------------------------------------------------------------------------

@router.get("/admin/ping")
def admin_ping(user: models.User = Depends(require_roles("admin"))):
    return {"message": "Bienvenue, admin."}


@router.get("/admin/login-events", response_model=list[schemas.LoginEventRead])
def admin_login_events(
    limit: int = 100,
    user: models.User = Depends(require_roles("admin")),
    db: Session = Depends(get_db),
):
    """Consulte le journal des connexions (admin uniquement)."""
    rows = db.scalars(
        select(models.LoginEvent)
        .order_by(models.LoginEvent.created_at.desc())
        .limit(limit)
    ).all()
    return rows


# ---------------------------------------------------------------------------
# Vérification email
# ---------------------------------------------------------------------------

@router.get("/verify-email", status_code=status.HTTP_200_OK)
def verify_email(token: str, db: Session = Depends(get_db)):
    """
    Confirme l'adresse email via le lien reçu par email.
    GET /auth/verify-email?token=<jwt>
    """
    try:
        payload = decode_email_verify_token(token)
    except jwt.InvalidTokenError:
        raise HTTPException(
            status.HTTP_400_BAD_REQUEST,
            "Lien de vérification invalide ou expiré.",
        )

    import uuid as _uuid
    user = db.get(models.User, _uuid.UUID(payload["sub"]))

    if user is None or not user.is_active:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Utilisateur introuvable.")

    # Vérifie que l'email n'a pas changé entre l'inscription et la confirmation
    if user.email != payload.get("email"):
        raise HTTPException(
            status.HTTP_400_BAD_REQUEST,
            "Lien de vérification invalide.",
        )

    if user.is_email_verified:
        return {"message": "Email déjà vérifié."}

    user.is_email_verified = True
    db.commit()
    return {"message": "Email vérifié avec succès. Vous pouvez maintenant vous connecter."}


@router.post("/resend-verification", status_code=status.HTTP_200_OK)
def resend_verification(
    user: models.User = Depends(get_current_user),
):
    """
    Renvoie l'email de vérification à l'utilisateur connecté.
    Utile si le premier email n'est pas arrivé.
    """
    if user.is_email_verified:
        raise HTTPException(status.HTTP_409_CONFLICT, "Email déjà vérifié.")

    send_verification_email(user.id, user.email)
    return {"message": "Email de vérification renvoyé."}


# ---------------------------------------------------------------------------
# Mot de passe oublié
# ---------------------------------------------------------------------------

@router.post("/forgot-password", status_code=status.HTTP_200_OK)
def forgot_password(data: schemas.ForgotPasswordRequest, db: Session = Depends(get_db)):
    """
    Envoie un lien de réinitialisation si l'email existe.
    Répond toujours 200 pour ne pas exposer l'existence du compte (anti-énumération).
    """
    email = data.email.lower()
    user = db.scalar(select(models.User).where(models.User.email == email))

    # On répond toujours OK même si l'email n'existe pas
    if user and user.is_active:
        # Le jeton embarque une empreinte du hash courant : il devient
        # invalide dès que le mot de passe change (usage unique).
        token = create_password_reset_token(user.id, user.email, user.password_hash)
        send_password_reset_email(user.id, user.email, token)

    return {"message": "Si cet email est enregistré, vous recevrez un lien de réinitialisation."}


@router.post("/reset-password", status_code=status.HTTP_200_OK)
def reset_password(data: schemas.ResetPasswordRequest, db: Session = Depends(get_db)):
    """
    Réinitialise le mot de passe avec un token valide reçu par email.
    """
    import uuid as _uuid

    from .security import decode_password_reset_token

    try:
        payload = decode_password_reset_token(data.token)
    except jwt.InvalidTokenError:
        raise HTTPException(
            status.HTTP_400_BAD_REQUEST,
            "Lien de réinitialisation invalide ou expiré.",
        )

    user = db.get(models.User, _uuid.UUID(payload["sub"]))
    if user is None or not user.is_active:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Utilisateur introuvable.")

    # Vérification que l'email n'a pas changé
    if user.email != payload.get("email"):
        raise HTTPException(status.HTTP_400_BAD_REQUEST, "Lien invalide.")

    # Usage unique : l'empreinte du hash courant doit correspondre à celle
    # émise dans le jeton. Dès que le mot de passe change, le lien meurt.
    if payload.get("pwd") != password_fingerprint(user.password_hash):
        raise HTTPException(
            status.HTTP_400_BAD_REQUEST,
            "Lien de réinitialisation déjà utilisé ou invalide.",
        )

    user.password_hash = hash_password(data.new_password)
    # Toutes les sessions (refresh tokens) sont révoquées dans la même
    # transaction que le nouveau mot de passe : aucune session ne survit.
    revoke_all_user_refresh_tokens(db, user.id)
    db.commit()
    return {"message": "Mot de passe réinitialisé avec succès."}


@router.post("/change-password", response_model=schemas.Token)
def change_password(
    data: schemas.ChangePasswordRequest,
    user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """
    Changement de mot de passe pour l'utilisateur connecté.
    Vérifie le mot de passe actuel, révoque toutes les sessions
    existantes et retourne une nouvelle paire de jetons pour la
    session en cours.
    """
    if not verify_password(data.current_password, user.password_hash):
        raise HTTPException(
            status.HTTP_401_UNAUTHORIZED, "Mot de passe actuel incorrect."
        )

    user.password_hash = hash_password(data.new_password)
    revoke_all_user_refresh_tokens(db, user.id)
    refresh = issue_refresh_token(db, user.id)
    db.commit()
    return schemas.Token(
        access_token=create_access_token(user.id, user.role),
        refresh_token=refresh,
    )

