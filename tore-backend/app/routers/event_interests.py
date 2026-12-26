"""Soirées sauvegardées (« Ça m'intéresse »)."""

from __future__ import annotations

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import func
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.deps.db import get_db
from app.legacy.monolith import _is_public_event_available, get_current_user
from db import now_utc
from models import AppUser, Bar, Event, EventInterest, EventJoin

router = APIRouter(tags=["event-interests"])


def _state(db: Session, event_id: int, user_id: str) -> dict:
    mine = db.query(EventInterest.id).filter(EventInterest.event_id == event_id, EventInterest.user_id == user_id).first()
    count = db.query(func.count(EventInterest.id)).filter(EventInterest.event_id == event_id).scalar() or 0
    return {"eventId": event_id, "interested": mine is not None, "count": int(count)}


def _visible_event_or_404(db: Session, event_id: int, user_id: str) -> Event:
    event = db.get(Event, event_id)
    if event is not None and _is_public_event_available(event):
        return event
    joined = db.query(EventJoin.id).filter(EventJoin.event_id == event_id, EventJoin.user_id == user_id).first()
    if event is None or joined is None:
        raise HTTPException(status_code=404, detail={"reason": "event_not_found"})
    return event


@router.get("/events/{event_id}/interest")
def get_interest(event_id: int, user: AppUser = Depends(get_current_user), db: Session = Depends(get_db)):
    _visible_event_or_404(db, event_id, user.id)
    return _state(db, event_id, user.id)


@router.put("/events/{event_id}/interest")
def add_interest(event_id: int, user: AppUser = Depends(get_current_user), db: Session = Depends(get_db)):
    _visible_event_or_404(db, event_id, user.id)
    try:
        db.add(EventInterest(event_id=event_id, user_id=user.id))
        db.commit()
    except IntegrityError:
        db.rollback()  # déjà sauvegardée : l'action est rejouable
    return _state(db, event_id, user.id)


@router.delete("/events/{event_id}/interest")
def remove_interest(event_id: int, user: AppUser = Depends(get_current_user), db: Session = Depends(get_db)):
    db.query(EventInterest).filter(EventInterest.event_id == event_id, EventInterest.user_id == user.id).delete()
    db.commit()
    return _state(db, event_id, user.id)


@router.get("/me/interests")
def my_interests(user: AppUser = Depends(get_current_user), db: Session = Depends(get_db)):
    now = now_utc()
    rows = (
        db.query(Event, Bar)
        .join(EventInterest, EventInterest.event_id == Event.id)
        .join(Bar, Bar.id == Event.bar_id, isouter=True)
        .filter(EventInterest.user_id == user.id, Event.ends_at >= now)
        .order_by(Event.starts_at.asc())
        .limit(100)
        .all()
    )
    return {
        "items": [
            {
                "id": event.id,
                "name": event.name,
                "startAt": event.starts_at.isoformat(),
                "endAt": event.ends_at.isoformat(),
                "venue": event.venue,
                "barId": event.bar_id,
                "barName": bar.name if bar else None,
                "hostName": event.host_display_name,
                "eventType": event.event_type,
                "visibility": (event.visibility or "PRIVATE").upper(),
                "status": "LIVE" if event.starts_at <= now else "UPCOMING",
            }
            for event, bar in rows
        ]
    }
