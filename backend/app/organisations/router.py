"""
Module Organisations — RBAC multi-membres.

Rôles internes :
  owner   — créateur de l'organisation (attribué automatiquement)
  manager — peut gérer les offres et missions
  finance — peut déclencher les paiements

Isolation : chaque endpoint vérifie que l'utilisateur authentifié
est membre de l'organisation demandée (anti-IDOR R09).
"""

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from ..auth import models as auth_models
from ..auth import schemas as auth_schemas
from ..auth.deps import get_current_user
from ..database import get_db

router = APIRouter(prefix="/organisations", tags=["organisations"])


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

def _get_org_or_404(org_id, db: Session) -> auth_models.Organisation:
    import uuid as _uuid
    try:
        oid = _uuid.UUID(str(org_id))
    except ValueError:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Organisation introuvable.")
    org = db.get(auth_models.Organisation, oid)
    if org is None or not org.is_active:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Organisation introuvable.")
    return org


def _require_membership(
    org: auth_models.Organisation,
    user: auth_models.User,
    db: Session,
    allowed_roles: list[str] | None = None,
) -> auth_models.OrganisationMember:
    """
    Vérifie que l'utilisateur est membre de l'organisation.
    Retourne 404 dans tous les cas (membre absent ou rôle insuffisant)
    pour ne pas révéler l'existence d'une organisation (R09, anti-IDOR).
    """
    member = db.scalar(
        select(auth_models.OrganisationMember).where(
            auth_models.OrganisationMember.organisation_id == org.id,
            auth_models.OrganisationMember.user_id == user.id,
        )
    )
    if member is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Ressource introuvable.")
    if allowed_roles and member.org_role not in allowed_roles:
        raise HTTPException(status.HTTP_403_FORBIDDEN, "Rôle insuffisant.")
    return member


# ---------------------------------------------------------------------------
# Créer une organisation
# ---------------------------------------------------------------------------

@router.post("/", response_model=auth_schemas.OrgRead, status_code=status.HTTP_201_CREATED)
def create_organisation(
    data: auth_schemas.OrgCreate,
    user: auth_models.User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Seul un utilisateur avec le rôle global 'entreprise' peut créer une organisation."""
    if user.role != "entreprise":
        raise HTTPException(status.HTTP_403_FORBIDDEN, "Réservé aux comptes entreprise.")

    existing = db.scalar(
        select(auth_models.Organisation).where(auth_models.Organisation.name == data.name)
    )
    if existing:
        raise HTTPException(status.HTTP_409_CONFLICT, "Nom d'organisation déjà utilisé.")

    org = auth_models.Organisation(name=data.name, owner_id=user.id)
    db.add(org)
    db.flush()  # obtenir l'id avant d'ajouter le membre

    # Le créateur devient automatiquement owner
    db.add(auth_models.OrganisationMember(
        organisation_id=org.id,
        user_id=user.id,
        org_role="owner",
    ))
    db.commit()
    db.refresh(org)
    return org


# ---------------------------------------------------------------------------
# Mes organisations (pour l'app : détection « aucune entreprise créée »)
# ---------------------------------------------------------------------------

@router.get("/mine", response_model=list[auth_schemas.OrgRead])
def my_organisations(
    user: auth_models.User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Liste les organisations dont l'utilisateur connecté est membre."""
    orgs = db.scalars(
        select(auth_models.Organisation)
        .join(auth_models.OrganisationMember)
        .where(
            auth_models.OrganisationMember.user_id == user.id,
            auth_models.Organisation.is_active.is_(True),
        )
    ).all()
    return orgs


# ---------------------------------------------------------------------------
# Consulter une organisation
# ---------------------------------------------------------------------------

@router.get("/{org_id}", response_model=auth_schemas.OrgRead)
def get_organisation(
    org_id,
    user: auth_models.User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    org = _get_org_or_404(org_id, db)
    _require_membership(org, user, db)
    return org


# ---------------------------------------------------------------------------
# Membres
# ---------------------------------------------------------------------------

@router.get("/{org_id}/members", response_model=list[auth_schemas.MemberRead])
def list_members(
    org_id,
    user: auth_models.User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    org = _get_org_or_404(org_id, db)
    _require_membership(org, user, db)
    rows = db.execute(
        select(auth_models.OrganisationMember, auth_models.User)
        .join(auth_models.User, auth_models.OrganisationMember.user_id == auth_models.User.id)
        .where(auth_models.OrganisationMember.organisation_id == org.id)
    ).all()
    return [
        auth_schemas.MemberRead(
            id=m.id,
            user_id=m.user_id,
            org_role=m.org_role,
            joined_at=m.joined_at,
            email=u.email,
            display_name=u.display_name or u.email.split("@")[0],
        )
        for m, u in rows
    ]


@router.post("/{org_id}/members", response_model=auth_schemas.MemberRead, status_code=status.HTTP_201_CREATED)
def invite_member(
    org_id,
    data: auth_schemas.MemberInvite,
    user: auth_models.User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """
    Invite un membre à l'organisation.
    - Si la personne a déjà un compte → elle est simplement ajoutée.
    - Si elle n'a pas de compte → un compte 'freelance' lui est créé
      avec un mot de passe temporaire aléatoire, et un email d'invitation
      lui est envoyé APRÈS validation en base.
    Seul l'owner peut effectuer cette opération.
    """
    import secrets as _secrets

    from ..auth.email import send_invitation_email
    from ..auth.security import hash_password

    org = _get_org_or_404(org_id, db)
    _require_membership(org, user, db, allowed_roles=["owner"])

    email_lower = data.email.lower()
    invitee = db.scalar(
        select(auth_models.User).where(auth_models.User.email == email_lower)
    )

    temp_password: str | None = None
    if invitee is None:
        # Création automatique d'un compte freelance avec mot de passe temporaire.
        temp_password = _secrets.token_urlsafe(16)
        invitee = auth_models.User(
            email=email_lower,
            password_hash=hash_password(temp_password),
            role="freelance",
            is_active=True,
        )
        db.add(invitee)
        db.flush()

    already = db.scalar(
        select(auth_models.OrganisationMember).where(
            auth_models.OrganisationMember.organisation_id == org.id,
            auth_models.OrganisationMember.user_id == invitee.id,
        )
    )
    if already:
        raise HTTPException(status.HTTP_409_CONFLICT, "Déjà membre.")

    member = auth_models.OrganisationMember(
        organisation_id=org.id,
        user_id=invitee.id,
        org_role=data.org_role,
    )
    db.add(member)
    db.commit()
    db.refresh(member)

    if temp_password is not None:
        send_invitation_email(
            invitee_email=email_lower,
            org_name=org.name,
            org_role=data.org_role,
            temp_password=temp_password,
        )

    return auth_schemas.MemberRead(
        id=member.id,
        user_id=member.user_id,
        org_role=member.org_role,
        joined_at=member.joined_at,
        email=invitee.email,
        display_name=invitee.display_name or invitee.email.split("@")[0],
    )


@router.delete("/{org_id}/members/{member_id}", status_code=status.HTTP_204_NO_CONTENT)
def remove_member(
    org_id,
    member_id,
    user: auth_models.User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Seul l'owner peut retirer un membre. L'owner ne peut pas se retirer lui-même."""
    org = _get_org_or_404(org_id, db)
    _require_membership(org, user, db, allowed_roles=["owner"])

    import uuid as _uuid
    try:
        mid = _uuid.UUID(str(member_id))
    except ValueError:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Membre introuvable.")

    member = db.get(auth_models.OrganisationMember, mid)
    if member is None or str(member.organisation_id) != str(org.id):
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Membre introuvable.")
    if str(member.user_id) == str(user.id):
        raise HTTPException(status.HTTP_400_BAD_REQUEST, "L'owner ne peut pas se retirer.")

    db.delete(member)
    db.commit()
