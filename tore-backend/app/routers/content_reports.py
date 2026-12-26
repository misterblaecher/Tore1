"""Signalement de contenus des structures, et bilan comparé des soirées."""

from __future__ import annotations

from typing import Literal, Optional

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel, Field
from sqlalchemy import func
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.deps.db import get_db
from app.legacy.monolith import _require_global_admin, get_current_user
from app.routers.forum import _structure_or_404
from app.services.audit_service import write_audit_log
from app.services.structure_rbac import require_capability
from db import now_utc
from models import (
    AppUser,
    ContentReport,
    Entry,
    Event,
    EventCost,
    EventJoin,
    Order,
    OrgaPost,
    Organization,
    StructureAlbum,
    StructureDiscussionPost,
    StructureMedia,
    StructurePage,
)
from partner_auth import current_identity

router = APIRouter(tags=["content-reports"])

TargetType = Literal["STRUCTURE", "ALBUM", "PHOTO", "PAGE", "POST", "DISCUSSION", "EVENT"]
Reason = Literal["PRIVACY", "HARASSMENT", "HATE", "SEXUAL", "VIOLENCE", "SPAM", "OTHER"]


class ReportIn(BaseModel):
    targetType: TargetType
    targetId: Optional[int] = None
    reason: Reason
    details: Optional[str] = Field(default=None, max_length=1000)


class ReportPatchIn(BaseModel):
    status: Literal["OPEN", "RESOLVED", "DISMISSED"]
    note: Optional[str] = Field(default=None, max_length=500)


def _target_id(db: Session, org: Organization, target_type: str, target_id: Optional[int]) -> int:
    if target_type == "STRUCTURE":
        return org.id
    models = {
        "ALBUM": (StructureAlbum, StructureAlbum.organization_id),
        "PAGE": (StructurePage, StructurePage.organization_id),
        "DISCUSSION": (StructureDiscussionPost, StructureDiscussionPost.organization_id),
        "POST": (OrgaPost, OrgaPost.organization_id),
    }
    found = None
    if target_type in models:
        model, owner = models[target_type]
        found = db.query(model.id).filter(model.id == target_id, owner == org.id).first()
    elif target_type == "PHOTO":
        found = (
            db.query(StructureMedia.id)
            .join(StructureAlbum, StructureAlbum.id == StructureMedia.album_id)
            .filter(StructureMedia.id == target_id, StructureAlbum.organization_id == org.id)
            .first()
        )
    elif target_type == "EVENT":
        found = (
            db.query(Event.id)
            .filter(Event.id == target_id, Event.host_type == "orga", Event.host_id == str(org.id))
            .first()
        )
    if found is None:
        raise HTTPException(status_code=404, detail={"reason": "target_not_found"})
    return int(target_id)


def _out(row: ContentReport, *, org: Optional[Organization] = None, admin: bool = False) -> dict:
    data = {
        "id": row.id,
        "targetType": row.target_type,
        "targetId": row.target_id,
        "reason": row.reason,
        "details": row.details,
        "status": row.status,
        "note": row.resolution_note,
        "createdAt": row.created_at.isoformat(),
        "handledAt": row.handled_at.isoformat() if row.handled_at else None,
    }
    if admin:  # la structure ne voit jamais qui a signalé
        data["reporterUserId"] = row.reporter_user_id
        data["structure"] = {"id": org.id, "slug": org.slug, "name": org.name} if org else None
    return data


@router.post("/forum/structures/{slug}/reports")
def create_report(slug: str, payload: ReportIn, user: AppUser = Depends(get_current_user), db: Session = Depends(get_db)):
    org = _structure_or_404(db, slug)
    target_id = _target_id(db, org, payload.targetType, payload.targetId)
    row = ContentReport(
        organization_id=org.id,
        target_type=payload.targetType,
        target_id=target_id,
        reporter_user_id=user.id,
        reason=payload.reason,
        details=(payload.details or "").strip() or None,
    )
    db.add(row)
    try:
        db.commit()
    except IntegrityError:
        db.rollback()  # déjà signalé par cette personne
    return {"ok": True}


def _patch(db: Session, row: Optional[ContentReport], payload: ReportPatchIn, handled_by: str) -> ContentReport:
    if row is None:
        raise HTTPException(status_code=404, detail={"reason": "report_not_found"})
    row.status = payload.status
    row.resolution_note = (payload.note or "").strip() or None
    row.handled_by = None if payload.status == "OPEN" else handled_by
    row.handled_at = None if payload.status == "OPEN" else now_utc()
    return row


@router.get("/forum/structures/{slug}/reports")
def list_reports(
    slug: str,
    status: Optional[str] = Query(default=None),
    user: AppUser = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    org = _structure_or_404(db, slug)
    require_capability(db, org.id, user, "visibility.manage")
    query = db.query(ContentReport).filter(ContentReport.organization_id == org.id)
    if status:
        query = query.filter(ContentReport.status == status.upper())
    return {"items": [_out(row) for row in query.order_by(ContentReport.id.desc()).limit(200).all()]}


@router.patch("/forum/structures/{slug}/reports/{report_id}")
def patch_report(
    slug: str, report_id: int, payload: ReportPatchIn,
    user: AppUser = Depends(get_current_user), db: Session = Depends(get_db),
):
    org = _structure_or_404(db, slug)
    actor = require_capability(db, org.id, user, "visibility.manage")
    row = _patch(db, db.query(ContentReport).filter_by(id=report_id, organization_id=org.id).first(), payload, user.id)
    write_audit_log(
        db, actor_partner_id=None, actor_user_id=user.id, actor_role=actor.role,
        action="forum.report.update", entity_type="content_report", entity_id=str(row.id),
        event_id=None, bar_id=None, payload={"structure_id": org.id, "status": row.status},
    )
    db.commit()
    return _out(row)


@router.get("/admin/reports")
def admin_reports(status: str = Query(default="OPEN"), identity=Depends(current_identity), db: Session = Depends(get_db)):
    _require_global_admin(identity)
    rows = (
        db.query(ContentReport, Organization)
        .join(Organization, Organization.id == ContentReport.organization_id)
        .filter(ContentReport.status == status.upper())
        .order_by(ContentReport.id.desc())
        .limit(200)
        .all()
    )
    return {"items": [_out(row, org=org, admin=True) for row, org in rows]}


@router.patch("/admin/reports/{report_id}")
def admin_patch_report(
    report_id: int, payload: ReportPatchIn, identity=Depends(current_identity), db: Session = Depends(get_db)
):
    _require_global_admin(identity)
    row = _patch(db, db.get(ContentReport, report_id), payload, f"partner:{identity['user_id']}")
    write_audit_log(
        db, actor_partner_id=identity["user_id"], actor_role=identity["role"],
        action="admin.report.update", entity_type="content_report", entity_id=str(row.id),
        event_id=None, bar_id=identity.get("bar_id"), payload={"status": row.status},
    )
    db.commit()
    return _out(row, org=db.get(Organization, row.organization_id), admin=True)


@router.get("/forum/structures/{slug}/stats/events")
def compare_events(slug: str, user: AppUser = Depends(get_current_user), db: Session = Depends(get_db)):
    """Les dernières soirées côte à côte ; les montants exigent le droit finances."""
    from app.services.structure_rbac import capabilities_for_membership

    org = _structure_or_404(db, slug)
    membership = require_capability(db, org.id, user, "stats.read")
    finance = "finance.read" in capabilities_for_membership(db, membership)
    events = (
        db.query(Event)
        .filter(Event.host_type == "orga", Event.host_id == str(org.id), Event.starts_at <= now_utc())
        .order_by(Event.starts_at.desc())
        .limit(12)
        .all()
    )
    ids = [event.id for event in events]

    def grouped(event_column, value, *filters) -> dict[int, int]:
        if not ids:
            return {}
        rows = db.query(event_column, value).filter(event_column.in_(ids), *filters).group_by(event_column).all()
        return {int(event_id): int(total or 0) for event_id, total in rows}

    not_cancelled = func.upper(Order.status) != "CANCELLED"
    participants = grouped(EventJoin.event_id, func.count(func.distinct(EventJoin.user_id)))
    entries = grouped(Entry.event_id, func.count(Entry.id), Entry.used.is_(True))
    orders = grouped(Order.event_id, func.count(Order.id), not_cancelled)
    revenue = grouped(Order.event_id, func.sum(Order.total_cents), not_cancelled) if finance else {}
    costs = grouped(EventCost.event_id, func.sum(EventCost.amount_cents)) if finance else {}
    return {
        "canReadFinance": finance,
        "items": [
            {
                "id": event.id,
                "name": event.name,
                "startsAt": event.starts_at.isoformat(),
                "participants": participants.get(event.id, 0),
                "entries": entries.get(event.id, 0),
                "orders": orders.get(event.id, 0),
                "revenueCents": revenue.get(event.id, 0) if finance else None,
                "costsCents": costs.get(event.id, 0) if finance else None,
                "resultCents": revenue.get(event.id, 0) - costs.get(event.id, 0) if finance else None,
            }
            for event in events
        ],
    }
