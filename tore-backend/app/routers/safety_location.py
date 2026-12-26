"""Partage temporaire de sa position avec son binôme (Safe Kit).

Seule la dernière position est gardée, et elle est supprimée à l'expiration.
Seul le binôme choisi par la personne la voit : ni l'orga, ni le staff.
"""

from __future__ import annotations

from datetime import timedelta

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session

from app.deps.db import get_db
from app.routers.safety_v1 import _app_user, _assert_module_on
from app.services.p3_common import ensure_event_action_allowed
from db import now_utc
from models import AppUser, EventSafetyBuddy, SafetyLocationShare

router = APIRouter(tags=["safety-v1"])


class LocationIn(BaseModel):
    lat: float = Field(ge=-90, le=90)
    lng: float = Field(ge=-180, le=180)
    minutes: int = Field(default=60, ge=5, le=240)


def _purge(db: Session) -> None:
    db.query(SafetyLocationShare).filter(SafetyLocationShare.expires_at <= now_utc()).delete(synchronize_session=False)


def _out(row: SafetyLocationShare, name: str | None = None) -> dict:
    data = {
        "lat": row.lat,
        "lng": row.lng,
        "updatedAt": row.updated_at.isoformat(),
        "expiresAt": row.expires_at.isoformat(),
    }
    if name is not None:
        data["name"] = name
    return data


@router.get("/events/{event_id}/safety/location")
def get_locations(event_id: int, user=Depends(_app_user), db: Session = Depends(get_db)):
    _assert_module_on(db, event_id)
    _purge(db)
    db.commit()
    mine = db.query(SafetyLocationShare).filter_by(event_id=event_id, user_id=user.id).first()
    shared = (
        db.query(SafetyLocationShare, AppUser)
        .join(
            EventSafetyBuddy,
            (EventSafetyBuddy.event_id == SafetyLocationShare.event_id)
            & (EventSafetyBuddy.user_id == SafetyLocationShare.user_id),
        )
        .join(AppUser, AppUser.id == SafetyLocationShare.user_id)
        .filter(SafetyLocationShare.event_id == event_id, EventSafetyBuddy.buddy_user_id == user.id)
        .all()
    )
    return {
        "mine": _out(mine) if mine else None,
        "sharedWithMe": [_out(row, sender.display_name or "Ton binôme") for row, sender in shared],
    }


@router.put("/events/{event_id}/safety/location")
def share_location(event_id: int, payload: LocationIn, user=Depends(_app_user), db: Session = Depends(get_db)):
    _assert_module_on(db, event_id)
    ensure_event_action_allowed(db, event_id, "safety_enabled", write=True)
    if db.query(EventSafetyBuddy.id).filter_by(event_id=event_id, user_id=user.id).first() is None:
        raise HTTPException(status_code=409, detail={"reason": "buddy_required", "message": "Choose a buddy first"})
    now = now_utc()
    row = db.query(SafetyLocationShare).filter_by(event_id=event_id, user_id=user.id).first()
    if row is None:
        row = SafetyLocationShare(event_id=event_id, user_id=user.id)
        db.add(row)
    row.lat, row.lng = payload.lat, payload.lng
    row.updated_at = now
    row.expires_at = now + timedelta(minutes=payload.minutes)
    db.commit()
    return _out(row)


@router.delete("/events/{event_id}/safety/location")
def stop_sharing(event_id: int, user=Depends(_app_user), db: Session = Depends(get_db)):
    # Toujours possible, même module coupé ou soirée finie.
    db.query(SafetyLocationShare).filter_by(event_id=event_id, user_id=user.id).delete()
    db.commit()
    return {"ok": True}
