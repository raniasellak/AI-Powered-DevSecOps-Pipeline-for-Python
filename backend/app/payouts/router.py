"""Compte de versement du freelance (P4, EF-31).

Regles de securite (prise de controle de compte -> detournement des paiements) :
- un seul compte de versement par utilisateur ;
- creation et modification exigent le code MFA (TOTP) du titulaire : un
  mot de passe ou un jeton vole ne suffit pas ;
- une modification ne prend effet qu'apres un delai (48 h par defaut) ;
  pendant ce delai, l'ancien compte reste celui des versements ;
- chaque demande, annulation ou activation est notifiee par email et
  ecrite dans le journal d'audit chaine (P3) ;
- le titulaire peut annuler une demande en attente sans MFA (si quelqu'un
  d'autre l'a faite, il doit pouvoir la bloquer vite) ;
- l'IBAN n'est jamais renvoye en entier, ni dans l'API, ni dans les emails.
"""

from datetime import UTC, datetime, timedelta

from fastapi import APIRouter, Depends, HTTPException, Response, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from ..auth.deps import get_current_user
from ..auth.mfa import verify_totp
from ..auth.models import User
from ..config import settings
from ..database import get_db
from ..invoices.service import append_audit_entry
from ..payments import mailer
from . import models, schemas
from .schemas import mask_iban

router = APIRouter(prefix="/me/payout-account", tags=["payouts"])

SUBJECT = "InvoicePay - Compte de versement"


def _now() -> datetime:
    return datetime.now(UTC)


def _aware(dt: datetime) -> datetime:
    # SQLite relit les dates sans fuseau
    return dt if dt.tzinfo else dt.replace(tzinfo=UTC)


def _freelance(user: User = Depends(get_current_user)) -> User:
    if user.role != "freelance":
        raise HTTPException(
            status.HTTP_403_FORBIDDEN,
            "Seul un freelance recoit des versements.",
        )
    return user


def _audit(
    db: Session, user: User, account: models.PayoutAccount, action: str, iban: str
):
    append_audit_entry(
        actor_id=user.id,
        action=action,
        resource="payout_account",
        resource_id=str(account.id),
        db=db,
        detail=mask_iban(iban),
    )


def _apply_due_change(db: Session, account: models.PayoutAccount, user: User) -> None:
    """Active la modification en attente si son delai est passe."""
    if account.pending_iban is None or _aware(account.pending_effective_at) > _now():
        return
    account.iban = account.pending_iban
    account.holder_name = account.pending_holder_name
    account.pending_iban = account.pending_holder_name = None
    account.pending_effective_at = None
    account.updated_at = _now()
    _audit(db, user, account, "payout.change_applied", account.iban)
    db.commit()
    mailer.send_email(
        user.email,
        SUBJECT,
        f"Votre nouveau compte de versement ({mask_iban(account.iban)}) est actif.",
    )


def _read(account: models.PayoutAccount) -> schemas.PayoutAccountRead:
    pending = None
    if account.pending_iban is not None:
        pending = schemas.PendingChangeRead(
            holder_name=account.pending_holder_name,
            iban_masked=mask_iban(account.pending_iban),
            effective_at=_aware(account.pending_effective_at),
        )
    return schemas.PayoutAccountRead(
        holder_name=account.holder_name,
        iban_masked=mask_iban(account.iban),
        pending_change=pending,
    )


def _load(db: Session, user: User) -> models.PayoutAccount | None:
    return db.scalar(
        select(models.PayoutAccount).where(models.PayoutAccount.user_id == user.id)
    )


@router.get("", response_model=schemas.PayoutAccountRead)
def get_payout_account(
    user: User = Depends(_freelance),
    db: Session = Depends(get_db),
):
    account = _load(db, user)
    if account is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Aucun compte de versement.")
    _apply_due_change(db, account, user)
    return _read(account)


@router.put("", response_model=schemas.PayoutAccountRead)
def set_payout_account(
    body: schemas.PayoutAccountUpdate,
    response: Response,
    user: User = Depends(_freelance),
    db: Session = Depends(get_db),
):
    """Cree le compte (actif tout de suite) ou demande sa modification
    (active apres le delai, 202)."""
    if not user.totp_enabled or not user.totp_secret:
        raise HTTPException(
            status.HTTP_403_FORBIDDEN,
            "Activez la MFA avant d'enregistrer un compte de versement.",
        )
    if not verify_totp(user.totp_secret, body.code):
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Code MFA invalide.")

    account = _load(db, user)
    if account is None:
        account = models.PayoutAccount(
            user_id=user.id, holder_name=body.holder_name, iban=body.iban
        )
        db.add(account)
        db.flush()
        _audit(db, user, account, "payout.created", body.iban)
        db.commit()
        mailer.send_email(
            user.email,
            SUBJECT,
            f"Un compte de versement ({mask_iban(body.iban)}) a ete enregistre. "
            "Si ce n'est pas vous, changez votre mot de passe et prevenez le support.",
        )
        response.status_code = status.HTTP_201_CREATED
        return _read(account)

    _apply_due_change(db, account, user)
    if body.iban == account.iban and body.holder_name == account.holder_name:
        return _read(account)
    effective_at = _now() + timedelta(hours=settings.payout_change_delay_hours)
    account.pending_iban = body.iban
    account.pending_holder_name = body.holder_name
    account.pending_effective_at = effective_at
    account.updated_at = _now()
    _audit(db, user, account, "payout.change_requested", body.iban)
    db.commit()
    mailer.send_email(
        user.email,
        SUBJECT,
        f"Une modification de votre compte de versement a ete demandee : "
        f"{mask_iban(body.iban)}. Elle prendra effet le "
        f"{effective_at:%d/%m/%Y a %H:%M} (UTC). D'ici la, les versements vont "
        f"toujours sur {mask_iban(account.iban)}. Si ce n'est pas vous, annulez "
        "la demande dans Securite > Compte de versement et changez votre mot de passe.",
    )
    response.status_code = status.HTTP_202_ACCEPTED
    return _read(account)


@router.delete("/pending", response_model=schemas.PayoutAccountRead)
def cancel_pending_change(
    user: User = Depends(_freelance),
    db: Session = Depends(get_db),
):
    account = _load(db, user)
    if account is None or account.pending_iban is None:
        raise HTTPException(
            status.HTTP_404_NOT_FOUND, "Aucune modification en attente."
        )
    if _aware(account.pending_effective_at) <= _now():
        _apply_due_change(db, account, user)
        raise HTTPException(
            status.HTTP_409_CONFLICT, "La modification est deja active."
        )
    cancelled = account.pending_iban
    account.pending_iban = account.pending_holder_name = None
    account.pending_effective_at = None
    account.updated_at = _now()
    _audit(db, user, account, "payout.change_cancelled", cancelled)
    db.commit()
    mailer.send_email(
        user.email,
        SUBJECT,
        f"La modification vers {mask_iban(cancelled)} a ete annulee. "
        f"Les versements restent sur {mask_iban(account.iban)}.",
    )
    return _read(account)
