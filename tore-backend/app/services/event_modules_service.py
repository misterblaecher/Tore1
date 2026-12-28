from __future__ import annotations

from sqlalchemy.orm import Session

from db import now_utc
from models import Event, EventConfig, EventModuleConfig


def get_or_create_event_modules(db: Session, event_id: int) -> EventModuleConfig:
    cfg = db.query(EventModuleConfig).filter(EventModuleConfig.event_id == event_id).first()
    if cfg:
        return cfg
    # Ouvrir le portail ne doit pas couper un Polymarket déjà activé sur le Forum.
    cfg = EventModuleConfig(event_id=event_id, polymarket_enabled=_forum_polymarket(db, event_id))
    db.add(cfg)
    db.commit()
    db.refresh(cfg)
    return cfg


def _polymarket_choice(modules_on: dict | None) -> bool | None:
    """Case cochée à la création ; l'app l'enregistre sous « polymarket_event »."""
    modules = modules_on or {}
    value = modules.get("polymarket", modules.get("polymarket_event"))
    return None if value is None else bool(value)


def _forum_polymarket(db: Session, event_id: int) -> bool:
    event = db.get(Event, event_id)
    return bool(event and _polymarket_choice(event.modules_on))


def polymarket_enabled(db: Session, event_id: int) -> bool:
    """Module actif via la configuration de l'app, ou coché sur la page de la soirée.

    Quand le portail a sa propre configuration de modules, elle garde le dernier mot
    sur la case du Forum.
    """
    cfg = db.query(EventConfig).filter(EventConfig.event_id == event_id).first()
    if cfg and cfg.allow_user_bets:
        return True
    if not _forum_polymarket(db, event_id):
        return False
    row = db.query(EventModuleConfig).filter(EventModuleConfig.event_id == event_id).first()
    return row is None or bool(row.polymarket_enabled)


def sync_forum_polymarket(db: Session, event_id: int, modules_on: dict | None) -> None:
    """La case du Forum doit activer et couper réellement le module."""
    enabled = _polymarket_choice(modules_on)
    if enabled is None:
        return
    row = db.query(EventModuleConfig).filter(EventModuleConfig.event_id == event_id).first()
    if row and bool(row.polymarket_enabled) != enabled:
        row.polymarket_enabled = enabled
        row.updated_at = now_utc()
    cfg = db.query(EventConfig).filter(EventConfig.event_id == event_id).first()
    if cfg and not enabled and cfg.allow_user_bets:
        cfg.allow_user_bets = False
        cfg.updated_at = now_utc()


def update_event_modules(db: Session, cfg: EventModuleConfig, payload: dict, actor_user_id: int) -> EventModuleConfig:
    changed = False
    for field in [
        "orders_enabled",
        "market_enabled",
        "battles_enabled",
        "hunt_enabled",
        "polymarket_enabled",
        "entry_enabled",
        "checkins_enabled",
        "wifi_enabled",
        "safety_enabled",
    ]:
        value = payload.get(field)
        if value is None:
            continue
        if getattr(cfg, field) != value:
            setattr(cfg, field, value)
            changed = True
    if changed:
        cfg.updated_at = now_utc()
        cfg.updated_by_user_id = actor_user_id
        db.add(cfg)
        db.flush()
    return cfg
