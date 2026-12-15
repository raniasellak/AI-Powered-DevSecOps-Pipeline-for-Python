import uuid
from typing import Literal

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, ConfigDict, EmailStr, Field
from sqlalchemy import select
from sqlalchemy.orm import Session

from ..auth.deps import get_current_user, require_roles
from ..auth.models import User
from ..database import get_db
from .deps import require_org_role
from .models import FINANCE, MANAGER, OWNER, Membership, Organization

router = APIRouter(prefix="/organizations", tags=["organizations"])


class OrganizationCreate(BaseModel):
    name: str = Field(min_length=2, max_length=200)


class OrganizationRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    name: str


class MemberAdd(BaseModel):
    email: EmailStr
    # "owner" n'est pas attribuable : un seul proprietaire, le createur
    role: Literal["manager", "finance"]


class MemberRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    user_id: uuid.UUID
    organization_id: uuid.UUID
    role: str


@router.post("", response_model=OrganizationRead, status_code=status.HTTP_201_CREATED)
def create_organization(
    data: OrganizationCreate,
    db: Session = Depends(get_db),
    user: User = Depends(require_roles("entreprise")),
):
    org = Organization(name=data.name)
    db.add(org)
    db.flush()
    db.add(Membership(user_id=user.id, organization_id=org.id, role=OWNER))
    db.commit()
    db.refresh(org)
    return org


@router.post(
    "/{organization_id}/members",
    response_model=MemberRead,
    status_code=status.HTTP_201_CREATED,
)
def add_member(
    organization_id: uuid.UUID,
    data: MemberAdd,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    require_org_role(db, user.id, organization_id, (OWNER,))

    member = db.scalar(select(User).where(User.email == data.email.lower()))
    # Seul un compte "entreprise" peut rejoindre une organisation
    if member is None or member.role != "entreprise":
        raise HTTPException(status.HTTP_400_BAD_REQUEST, "Ajout impossible.")
    exists = db.scalar(
        select(Membership).where(
            Membership.user_id == member.id,
            Membership.organization_id == organization_id,
        )
    )
    if exists:
        raise HTTPException(status.HTTP_409_CONFLICT, "Deja membre.")

    membership = Membership(
        user_id=member.id, organization_id=organization_id, role=data.role
    )
    db.add(membership)
    db.commit()
    db.refresh(membership)
    return membership


@router.get("/{organization_id}/members", response_model=list[MemberRead])
def list_members(
    organization_id: uuid.UUID,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    require_org_role(db, user.id, organization_id, (OWNER, MANAGER, FINANCE))
    return list(
        db.scalars(
            select(Membership).where(Membership.organization_id == organization_id)
        )
    )
