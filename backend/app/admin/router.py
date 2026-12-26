"""Interface d'administration (P4, EF-32) : utilisateurs, transactions,
alertes de fraude, journal d'audit et moderation.

Regles de securite :
- toutes les routes exigent le role "admin" (403 sinon, 401 sans jeton) ;
- les listes sont paginees (limit / offset bornes, comme P2) ;
- l'admin ne voit jamais un hash de mot de passe ni un secret TOTP ;
- suspendre un compte demande un motif, coupe ses sessions (refresh tokens
  revoques, l'access token est refuse car le compte est inactif) et laisse
  une trace dans le journal d'audit chaine de P3 ;
- un admin ne peut ni se suspendre lui-meme ni suspendre un autre admin.
"""

import uuid

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from ..auth.deps import require_roles
from ..auth.models import User
from ..auth.refresh import revoke_all_user_refresh_tokens
from ..config import settings
from ..database import get_db
from ..invoices.models import AuditLog
from ..invoices.service import append_audit_entry, verify_audit_chain
from ..missions.models import Mission
from ..missions.router import Page
from ..payments import models as payment_models
from . import schemas

router = APIRouter(prefix="/admin", tags=["admin"])

require_admin = require_roles("admin")


def _payment_rows(stmt, db: Session) -> list[schemas.AdminPaymentRead]:
    return [
        schemas.AdminPaymentRead(
            id=payment.id,
            mission_id=payment.mission_id,
            mission_title=title,
            amount=payment.amount,
            currency=payment.currency,
            status=payment.status,
            fraud_score=payment.fraud_score,
            fraud_reasons=payment.fraud_reasons.split(",")
            if payment.fraud_reasons
            else [],
            created_at=payment.created_at,
            captured_at=payment.captured_at,
        )
        for payment, title in db.execute(stmt).all()
    ]


def _payments_query():
    return select(payment_models.Payment, Mission.title).join(
        Mission, Mission.id == payment_models.Payment.mission_id
    )


@router.get("/overview", response_model=schemas.AdminOverview)
def overview(
    _: User = Depends(require_admin),
    db: Session = Depends(get_db),
):
    """Chiffres du tableau de bord."""
    Payment = payment_models.Payment
    by_status = dict(
        db.execute(select(Payment.status, func.count()).group_by(Payment.status)).all()
    )
    totals = dict(
        db.execute(
            select(Payment.currency, func.sum(Payment.amount))
            .where(Payment.status == payment_models.PAYMENT_CAPTURED)
            .group_by(Payment.currency)
        ).all()
    )
    chain = verify_audit_chain(db)
    return schemas.AdminOverview(
        users_total=db.scalar(select(func.count()).select_from(User)),
        users_suspended=db.scalar(
            select(func.count()).select_from(User).where(User.is_active.is_(False))
        ),
        payments_by_status={
            s: by_status.get(s, 0) for s in payment_models.PAYMENT_STATUSES
        },
        captured_totals=totals,
        fraud_alerts=db.scalar(
            select(func.count())
            .select_from(Payment)
            .where(Payment.fraud_score >= settings.fraud_alert_threshold)
        ),
        fraud_alert_threshold=settings.fraud_alert_threshold,
        audit_entries=chain["entries"],
        audit_chain_valid=chain["valid"],
    )


@router.get("/users", response_model=list[schemas.AdminUserRead])
def list_users(
    q: str | None = Query(None, max_length=100, description="Partie de l'email"),
    role: str | None = Query(None, max_length=30),
    page: Page = Depends(),
    _: User = Depends(require_admin),
    db: Session = Depends(get_db),
):
    stmt = select(User).order_by(User.created_at.desc(), User.id)
    if q:
        # Parametre lie par SQLAlchemy : pas d'injection possible
        stmt = stmt.where(User.email.ilike(f"%{q}%"))
    if role:
        stmt = stmt.where(User.role == role)
    return db.scalars(page.apply(stmt)).all()


@router.patch("/users/{user_id}/status", response_model=schemas.AdminUserRead)
def set_user_status(
    user_id: uuid.UUID,
    body: schemas.UserStatusUpdate,
    admin: User = Depends(require_admin),
    db: Session = Depends(get_db),
):
    """Moderation : suspendre ou reactiver un compte."""
    if user_id == admin.id:
        raise HTTPException(
            status.HTTP_400_BAD_REQUEST,
            "Vous ne pouvez pas modifier votre propre compte.",
        )
    user = db.get(User, user_id)
    if user is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Utilisateur introuvable.")
    if user.role == "admin":
        raise HTTPException(
            status.HTTP_403_FORBIDDEN, "Un compte admin ne peut pas etre suspendu ici."
        )
    if user.is_active == body.active:
        return user

    user.is_active = body.active
    if not body.active:
        revoke_all_user_refresh_tokens(db, user.id)
    # Trace et changement dans la meme transaction
    append_audit_entry(
        actor_id=admin.id,
        action="user.reactivated" if body.active else "user.suspended",
        resource="user",
        resource_id=str(user.id),
        db=db,
        detail=body.reason,
    )
    db.commit()
    db.refresh(user)
    return user


@router.get("/payments", response_model=list[schemas.AdminPaymentRead])
def list_payments(
    status_filter: str | None = Query(None, alias="status"),
    page: Page = Depends(),
    _: User = Depends(require_admin),
    db: Session = Depends(get_db),
):
    """Toutes les transactions, les plus recentes d'abord."""
    if (
        status_filter is not None
        and status_filter not in payment_models.PAYMENT_STATUSES
    ):
        raise HTTPException(status.HTTP_422_UNPROCESSABLE_CONTENT, "Statut inconnu.")
    stmt = _payments_query().order_by(
        payment_models.Payment.created_at.desc(), payment_models.Payment.id
    )
    if status_filter:
        stmt = stmt.where(payment_models.Payment.status == status_filter)
    return _payment_rows(page.apply(stmt), db)


@router.get("/fraud-alerts", response_model=list[schemas.AdminPaymentRead])
def list_fraud_alerts(
    page: Page = Depends(),
    _: User = Depends(require_admin),
    db: Session = Depends(get_db),
):
    """Paiements au-dessus du seuil d'alerte, les plus risques d'abord."""
    Payment = payment_models.Payment
    stmt = (
        _payments_query()
        .where(Payment.fraud_score >= settings.fraud_alert_threshold)
        .order_by(Payment.fraud_score.desc(), Payment.created_at.desc(), Payment.id)
    )
    return _payment_rows(page.apply(stmt), db)


@router.get("/audit-log", response_model=schemas.AuditLogPage)
def audit_log(
    page: Page = Depends(),
    _: User = Depends(require_admin),
    db: Session = Depends(get_db),
):
    """Journal d'audit chaine (P3), du plus recent au plus ancien, avec
    le resultat de la verification de toute la chaine."""
    chain = verify_audit_chain(db)
    rows = db.execute(
        page.apply(
            select(AuditLog, User.email)
            .outerjoin(User, User.id == AuditLog.actor_id)
            .order_by(AuditLog.seq.desc())
        )
    ).all()
    return schemas.AuditLogPage(
        chain_valid=chain["valid"],
        entries=chain["entries"],
        items=[
            schemas.AuditEntryRead(
                seq=entry.seq,
                actor_email=email,
                action=entry.action,
                resource=entry.resource,
                resource_id=entry.resource_id,
                detail=entry.detail,
                created_at=entry.created_at,
            )
            for entry, email in rows
        ],
    )
