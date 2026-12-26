"""Relie le module Comités de l'app aux structures du Forum.

Une structure (comité, cercle ou ordre) est l'unique source pour le nom, les
membres et les rôles. Le module Comités n'ajoute que ses propres outils :
baptême, glossaire et finances par année.
"""
from __future__ import annotations

from typing import Optional

from sqlalchemy import delete, event, inspect, or_
from sqlalchemy.orm import Session

from db import now_utc
from models import Committee, CommitteeMembership, CommitteeYear, Organization, OrganizationMembership
from app.models.structure_rbac import StructureMembershipRole
from app.services.structure_lifecycle import lifecycle_status, structure_is_published, visibility_settings

_LINKED_TYPES = {"COMMITTEE", "COMITE", "COMITÉ", "CIRCLE", "CERCLE", "ORDER", "ORDRE"}
_COMMITTEE_ROLES = {
    "OWNER": "OWNER",
    "PRESIDENT": "ADMIN",
    "VICE_PRESIDENT": "ADMIN",
    "ADMIN": "ADMIN",
    "MANAGER": "ADMIN",
    "BUREAU": "ADMIN",
    "SECRETARY": "MOD",
    "COMMUNICATION": "MOD",
    "ARCHIVIST": "MOD",
    "TREASURER": "MEMBER",
    "TRESORIER": "MEMBER",
    "STAFF": "MEMBER",
    "MEMBER": "MEMBER",
}
FINANCE_ROLES = {"TREASURER", "TRESORIER"}


@event.listens_for(OrganizationMembership, "after_update")
def _drop_stale_role_assignments(_mapper, connection, membership) -> None:
    """Un changement de rôle, où qu'il soit fait, annule les droits attribués avant."""
    if inspect(membership).attrs.role.history.has_changes():
        connection.execute(
            delete(StructureMembershipRole.__table__).where(
                StructureMembershipRole.__table__.c.membership_id == membership.id
            )
        )


def _academic_year() -> str:
    today = now_utc()
    start = today.year if today.month >= 9 else today.year - 1
    return f"{start}-{start + 1}"


def _set(row, **values) -> bool:
    changed = False
    for name, value in values.items():
        if getattr(row, name) != value:
            setattr(row, name, value)
            changed = True
    return changed


def ensure_linked_committees(db: Session) -> None:
    """Crée ou met à jour le comité de chaque structure concernée."""
    changed = False
    linked = {
        row.organization_id: row
        for row in db.query(Committee).filter(Committee.organization_id.is_not(None)).all()
    }
    label = _academic_year()
    for org in db.query(Organization).order_by(Organization.id.asc()).all():
        committee = linked.get(org.id)
        if committee is None:
            if (org.org_type or "").strip().upper() not in _LINKED_TYPES or lifecycle_status(db, org.id) == "ARCHIVED":
                continue
            slug = (org.slug or f"structure-{org.id}")[:120]
            if db.query(Committee.id).filter(Committee.slug == slug).first() is not None:
                slug = f"{slug[:100]}-structure-{org.id}"
            committee = Committee(organization_id=org.id, name=(org.name or "Comité")[:120], slug=slug)
            db.add(committee)
            db.flush()
            changed = True
        public_description = org.description if visibility_settings(org)["description"] == "PUBLIC" else None
        changed |= _set(
            committee,
            name=(org.name or "Comité")[:120],
            description_public=public_description,
            logo_url=(org.logo_url or None) and org.logo_url[:512],
        )
        years = db.query(CommitteeYear).filter(CommitteeYear.committee_id == committee.id).all()
        if not any(year.year_label == label for year in years):
            for year in years:
                year.is_active = False
            db.add(CommitteeYear(committee_id=committee.id, year_label=label, is_active=True))
            changed = True
    if changed:
        db.commit()


def _structure_role(db: Session, organization_id: int, user_id: str) -> Optional[OrganizationMembership]:
    now = now_utc()
    return db.query(OrganizationMembership).filter(
        OrganizationMembership.organization_id == organization_id,
        OrganizationMembership.user_id == user_id,
        OrganizationMembership.status == "ACTIVE",
        OrganizationMembership.revoked_at.is_(None),
        or_(OrganizationMembership.starts_at.is_(None), OrganizationMembership.starts_at <= now),
        or_(OrganizationMembership.ends_at.is_(None), OrganizationMembership.ends_at > now),
    ).first()


def sync_member(db: Session, committee: Committee, user_id: str) -> None:
    """Recopie dans le comité l'accès actuel de la personne dans la structure."""
    source = _structure_role(db, committee.organization_id, user_id)
    role = _COMMITTEE_ROLES.get((source.role or "MEMBER").upper()) if source is not None else None
    row = db.query(CommitteeMembership).filter(
        CommitteeMembership.committee_id == committee.id,
        CommitteeMembership.user_id == user_id,
    ).first()
    if row is None:
        if role is None:
            return
        row = CommitteeMembership(
            committee_id=committee.id,
            user_id=user_id,
            joined_at=source.joined_at or now_utc(),
        )
        db.add(row)
    row.is_active = role is not None
    if role is not None:
        row.role = role
    db.flush()


def sync_members(db: Session, committee: Committee) -> None:
    user_ids = {
        row[0]
        for row in db.query(OrganizationMembership.user_id)
        .filter(OrganizationMembership.organization_id == committee.organization_id)
        .all()
    }
    user_ids.update(
        row[0] for row in db.query(CommitteeMembership.user_id).filter(CommitteeMembership.committee_id == committee.id).all()
    )
    for user_id in user_ids:
        sync_member(db, committee, user_id)


def is_treasurer(db: Session, committee: Committee, user_id: str) -> bool:
    source = _structure_role(db, committee.organization_id, user_id)
    return source is not None and (source.role or "").upper() in FINANCE_ROLES


def can_see_committee(db: Session, committee: Committee, user_id: Optional[str]) -> bool:
    """Une structure privée reste invisible pour les personnes extérieures."""
    if committee.organization_id is None:
        return True
    org = db.get(Organization, committee.organization_id)
    if org is None or lifecycle_status(db, org.id) == "ARCHIVED":
        return False
    if structure_is_published(db, org):
        return True
    return user_id is not None and _structure_role(db, org.id, user_id) is not None
