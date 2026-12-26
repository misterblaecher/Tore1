"""Points utiles de la carte : eau, toilettes, rendez-vous, points sûrs…"""

from __future__ import annotations

from typing import Literal, Optional

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel, Field
from sqlalchemy import or_
from sqlalchemy.orm import Session

from app.deps.db import get_db
from app.legacy.monolith import _is_public_event_available, _require_global_admin
from app.services.audit_service import write_audit_log
from app.services.authz_service import ensure_partner_role
from app.services.entry_service import get_owned_event_or_403
from db import now_utc
from models import Event, MapPoint
from partner_auth import current_identity

router = APIRouter(tags=["map-points"])

Kind = Literal["WATER", "TOILET", "MEETING", "SAFE", "TD", "FOOD"]


class PointIn(BaseModel):
    kind: Kind
    name: str = Field(min_length=2, max_length=120)
    note: Optional[str] = Field(default=None, max_length=280)
    lat: float = Field(ge=-90, le=90)
    lng: float = Field(ge=-180, le=180)


def _out(row: MapPoint) -> dict:
    return {
        "id": row.id,
        "eventId": row.event_id,
        "kind": row.kind,
        "name": row.name,
        "note": row.note,
        "lat": row.lat,
        "lng": row.lng,
    }


@router.get("/map/points")
def list_points(event_id: Optional[int] = Query(default=None, alias="eventId"), db: Session = Depends(get_db)):
    scope = MapPoint.event_id.is_(None)
    if event_id is not None:
        event = db.get(Event, event_id)
        if event is not None and _is_public_event_available(event):
            scope = or_(scope, MapPoint.event_id == event_id)
    rows = db.query(MapPoint).filter(MapPoint.is_active.is_(True), scope).order_by(MapPoint.id.asc()).limit(300).all()
    return {"items": [_out(row) for row in rows]}


def _create(db: Session, payload: PointIn, identity: dict, event_id: Optional[int]) -> dict:
    # Rejouable : le même point au même endroit n'est pas dupliqué.
    row = (
        db.query(MapPoint)
        .filter_by(event_id=event_id, kind=payload.kind, name=payload.name.strip(), lat=payload.lat, lng=payload.lng)
        .first()
    )
    if row is None:
        row = MapPoint(
            event_id=event_id,
            kind=payload.kind,
            name=payload.name.strip(),
            lat=payload.lat,
            lng=payload.lng,
            created_by=str(identity.get("user_id")),
        )
        db.add(row)
    row.note = (payload.note or "").strip() or None
    row.is_active = True
    row.updated_at = now_utc()
    db.flush()
    _audit(db, identity, "map.point.save", row)
    db.commit()
    return _out(row)


def _disable(db: Session, row: Optional[MapPoint], identity: dict) -> dict:
    if row is None:
        raise HTTPException(status_code=404, detail={"reason": "point_not_found"})
    row.is_active = False
    row.updated_at = now_utc()
    _audit(db, identity, "map.point.disable", row)
    db.commit()
    return {"ok": True}


def _audit(db: Session, identity: dict, action: str, row: MapPoint) -> None:
    write_audit_log(
        db,
        actor_partner_id=identity.get("user_id"),
        actor_role=identity.get("role"),
        action=action,
        entity_type="map_point",
        entity_id=str(row.id),
        event_id=row.event_id,
        bar_id=identity.get("bar_id"),
        payload={"kind": row.kind, "name": row.name},
    )


@router.post("/admin/map/points")
def admin_create_point(payload: PointIn, identity=Depends(current_identity), db: Session = Depends(get_db)):
    _require_global_admin(identity)
    return _create(db, payload, identity, None)


@router.delete("/admin/map/points/{point_id}")
def admin_disable_point(point_id: int, identity=Depends(current_identity), db: Session = Depends(get_db)):
    _require_global_admin(identity)
    return _disable(db, db.get(MapPoint, point_id), identity)


def _manager_event(db: Session, event_id: int, identity: dict) -> None:
    ensure_partner_role(identity, {"manager", "owner"})
    get_owned_event_or_403(db, event_id, identity["bar_id"])


@router.get("/partner/portal/orga/events/{event_id}/map/points")
def orga_list_points(event_id: int, identity=Depends(current_identity), db: Session = Depends(get_db)):
    _manager_event(db, event_id, identity)
    rows = db.query(MapPoint).filter_by(event_id=event_id, is_active=True).order_by(MapPoint.id.asc()).all()
    return {"items": [_out(row) for row in rows]}


@router.post("/partner/portal/orga/events/{event_id}/map/points")
def orga_create_point(event_id: int, payload: PointIn, identity=Depends(current_identity), db: Session = Depends(get_db)):
    _manager_event(db, event_id, identity)
    return _create(db, payload, identity, event_id)


@router.delete("/partner/portal/orga/events/{event_id}/map/points/{point_id}")
def orga_disable_point(event_id: int, point_id: int, identity=Depends(current_identity), db: Session = Depends(get_db)):
    _manager_event(db, event_id, identity)
    return _disable(db, db.query(MapPoint).filter_by(id=point_id, event_id=event_id).first(), identity)
