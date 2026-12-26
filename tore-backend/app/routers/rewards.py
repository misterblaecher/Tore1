"""XP, badges et avantages non financiers offerts par les bars et structures."""

from __future__ import annotations

import secrets
from datetime import datetime, timezone
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import func, or_
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.deps.db import get_db
from app.legacy.monolith import get_current_user
from app.routers.forum import _structure_or_404
from app.services.audit_service import write_audit_log
from app.services.authz_service import ensure_partner_role
from app.services.rewards_service import rewards_for
from app.services.structure_rbac import require_capability
from db import now_utc
from models import AppUser, Bar, Organization, RewardClaim, RewardPerk
from partner_auth import current_identity

router = APIRouter(tags=["rewards"])

_ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"


class PerkIn(BaseModel):
    title: str = Field(min_length=3, max_length=120)
    description: Optional[str] = Field(default=None, max_length=500)
    minLevel: int = Field(default=1, ge=1, le=50)
    stock: Optional[int] = Field(default=None, ge=1, le=100000)
    endsAt: Optional[datetime] = None


class RedeemIn(BaseModel):
    code: str = Field(min_length=6, max_length=16)


def _claimed(db: Session, perk_id: int) -> int:
    return int(db.query(func.count(RewardClaim.id)).filter(RewardClaim.perk_id == perk_id).scalar() or 0)


def _perk_out(db: Session, perk: RewardPerk) -> dict:
    owner = db.get(Bar, perk.bar_id) if perk.bar_id else db.get(Organization, perk.organization_id)
    return {
        "id": perk.id,
        "title": perk.title,
        "description": perk.description,
        "minLevel": perk.min_level,
        "offeredBy": owner.name if owner else None,
        "remaining": None if perk.stock is None else max(0, perk.stock - _claimed(db, perk.id)),
        "endsAt": perk.ends_at.isoformat() if perk.ends_at else None,
        "isActive": perk.is_active,
    }


def _open(query):
    return query.filter(RewardPerk.is_active.is_(True), or_(RewardPerk.ends_at.is_(None), RewardPerk.ends_at > now_utc()))


@router.get("/me/rewards")
def my_rewards(user: AppUser = Depends(get_current_user), db: Session = Depends(get_db)):
    return rewards_for(db, user.id)


@router.get("/rewards/perks")
def list_perks(user: AppUser = Depends(get_current_user), db: Session = Depends(get_db)):
    level = rewards_for(db, user.id)["level"]
    claims = {row.perk_id: row for row in db.query(RewardClaim).filter(RewardClaim.user_id == user.id).all()}
    perks = _open(db.query(RewardPerk)).order_by(RewardPerk.min_level.asc(), RewardPerk.id.desc()).limit(100).all()
    shown = {perk.id for perk in perks}
    missing = [perk_id for perk_id, claim in claims.items() if perk_id not in shown and claim.used_at is None]
    if missing:  # un code déjà obtenu reste visible tant qu'il n'est pas utilisé
        perks += db.query(RewardPerk).filter(RewardPerk.id.in_(missing)).all()
    items = []
    for perk in perks:
        claim = claims.get(perk.id)
        items.append(
            {
                **_perk_out(db, perk),
                "unlocked": level >= perk.min_level,
                "claim": {"code": claim.code, "used": claim.used_at is not None} if claim else None,
            }
        )
    return {"level": level, "items": items}


@router.post("/rewards/perks/{perk_id}/claim")
def claim_perk(perk_id: int, user: AppUser = Depends(get_current_user), db: Session = Depends(get_db)):
    if user.is_guest:
        raise HTTPException(status_code=403, detail={"reason": "account_required", "message": "Create an account first"})
    # Le verrou sur l'avantage empêche de dépasser le stock.
    perk = _open(db.query(RewardPerk)).filter(RewardPerk.id == perk_id).with_for_update().first()
    existing = db.query(RewardClaim).filter_by(perk_id=perk_id, user_id=user.id).first()
    if existing is not None:
        return {"code": existing.code, "used": existing.used_at is not None}
    if perk is None:
        raise HTTPException(status_code=404, detail={"reason": "perk_not_available"})
    if rewards_for(db, user.id)["level"] < perk.min_level:
        raise HTTPException(status_code=403, detail={"reason": "level_too_low", "minLevel": perk.min_level})
    if perk.stock is not None and _claimed(db, perk.id) >= perk.stock:
        raise HTTPException(status_code=409, detail={"reason": "out_of_stock"})
    code = "".join(secrets.choice(_ALPHABET) for _ in range(8))
    db.add(RewardClaim(perk_id=perk.id, user_id=user.id, code=code))
    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        existing = db.query(RewardClaim).filter_by(perk_id=perk_id, user_id=user.id).first()
        if existing is None:
            raise HTTPException(status_code=409, detail={"reason": "retry"})
        return {"code": existing.code, "used": existing.used_at is not None}
    return {"code": code, "used": False}


def _create(db: Session, payload: PerkIn, *, created_by: str, **owner) -> dict:
    ends_at = payload.endsAt
    if ends_at is not None and ends_at.tzinfo is not None:
        ends_at = ends_at.astimezone(timezone.utc).replace(tzinfo=None)
    # Rejouable : un avantage actif identique n'est pas créé deux fois.
    perk = db.query(RewardPerk).filter_by(title=payload.title.strip(), is_active=True, **owner).first()
    if perk is None:
        perk = RewardPerk(title=payload.title.strip(), created_by=created_by, **owner)
        db.add(perk)
    perk.description = (payload.description or "").strip() or None
    perk.min_level = payload.minLevel
    perk.stock = payload.stock
    perk.ends_at = ends_at
    db.flush()
    return _perk_out(db, perk)


def _redeem(db: Session, code: str, *, used_by: str, **owner) -> dict:
    row = (
        db.query(RewardClaim, RewardPerk)
        .join(RewardPerk, RewardPerk.id == RewardClaim.perk_id)
        .filter(RewardClaim.code == code.strip().upper())
        .filter_by(**owner)
        .with_for_update()
        .first()
    )
    if row is None:
        raise HTTPException(status_code=404, detail={"reason": "code_not_found"})
    claim, perk = row
    if claim.used_at is not None:
        raise HTTPException(status_code=409, detail={"reason": "code_already_used", "usedAt": claim.used_at.isoformat()})
    claim.used_at = now_utc()
    claim.used_by = used_by
    return {"ok": True, "title": perk.title}


def _partner_audit(db: Session, identity: dict, action: str, entity_id: str) -> None:
    write_audit_log(
        db,
        actor_partner_id=identity["user_id"],
        actor_role=identity["role"],
        action=action,
        entity_type="reward_perk",
        entity_id=entity_id,
        event_id=None,
        bar_id=identity["bar_id"],
        payload={},
    )
    db.commit()


@router.get("/partner/portal/perks")
def bar_perks(identity=Depends(current_identity), db: Session = Depends(get_db)):
    rows = db.query(RewardPerk).filter_by(bar_id=identity["bar_id"]).order_by(RewardPerk.id.desc()).limit(200).all()
    return {"items": [_perk_out(db, row) for row in rows]}


@router.post("/partner/portal/perks")
def bar_create_perk(payload: PerkIn, identity=Depends(current_identity), db: Session = Depends(get_db)):
    ensure_partner_role(identity, {"manager", "owner"})
    out = _create(db, payload, created_by=f"partner:{identity['user_id']}", bar_id=identity["bar_id"])
    _partner_audit(db, identity, "rewards.perk.save", str(out["id"]))
    return out


@router.delete("/partner/portal/perks/{perk_id}")
def bar_disable_perk(perk_id: int, identity=Depends(current_identity), db: Session = Depends(get_db)):
    ensure_partner_role(identity, {"manager", "owner"})
    row = db.query(RewardPerk).filter_by(id=perk_id, bar_id=identity["bar_id"]).first()
    if row is None:
        raise HTTPException(status_code=404, detail={"reason": "perk_not_found"})
    row.is_active = False
    _partner_audit(db, identity, "rewards.perk.disable", str(perk_id))
    return {"ok": True}


@router.post("/partner/portal/perks/redeem")
def bar_redeem(payload: RedeemIn, identity=Depends(current_identity), db: Session = Depends(get_db)):
    out = _redeem(db, payload.code, used_by=f"partner:{identity['user_id']}", bar_id=identity["bar_id"])
    _partner_audit(db, identity, "rewards.perk.redeem", payload.code.strip().upper()[:4] + "****")
    return out


def _structure(db: Session, slug: str, user: AppUser, capability: str) -> Organization:
    org = _structure_or_404(db, slug)
    require_capability(db, org.id, user, capability)
    return org


@router.get("/forum/structures/{slug}/perks")
def structure_perks(slug: str, user: AppUser = Depends(get_current_user), db: Session = Depends(get_db)):
    org = _structure(db, slug, user, "event.manage")
    rows = db.query(RewardPerk).filter_by(organization_id=org.id).order_by(RewardPerk.id.desc()).limit(200).all()
    return {"items": [_perk_out(db, row) for row in rows]}


@router.post("/forum/structures/{slug}/perks")
def structure_create_perk(slug: str, payload: PerkIn, user: AppUser = Depends(get_current_user), db: Session = Depends(get_db)):
    org = _structure(db, slug, user, "event.manage")
    out = _create(db, payload, created_by=user.id, organization_id=org.id)
    db.commit()
    return out


@router.delete("/forum/structures/{slug}/perks/{perk_id}")
def structure_disable_perk(slug: str, perk_id: int, user: AppUser = Depends(get_current_user), db: Session = Depends(get_db)):
    org = _structure(db, slug, user, "event.manage")
    row = db.query(RewardPerk).filter_by(id=perk_id, organization_id=org.id).first()
    if row is None:
        raise HTTPException(status_code=404, detail={"reason": "perk_not_found"})
    row.is_active = False
    db.commit()
    return {"ok": True}


@router.post("/forum/structures/{slug}/perks/redeem")
def structure_redeem(slug: str, payload: RedeemIn, user: AppUser = Depends(get_current_user), db: Session = Depends(get_db)):
    org = _structure(db, slug, user, "event.manage")
    out = _redeem(db, payload.code, used_by=user.id, organization_id=org.id)
    db.commit()
    return out
