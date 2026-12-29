"""Résolution et clôture automatiques des marchés.

* un marché objectif avec règle se résout seul à l'échéance, à partir des
  données de la soirée ;
* un marché résolu est payé dès que la fenêtre de contestation est passée,
  sauf contestation (l'organisateur tranche alors).

Pas de tâche planifiée sur l'hébergement actuel : les lectures de marchés
déclenchent ce passage. Chaque paiement garde sa clé d'idempotence, deux
passages simultanés ne paient donc jamais deux fois.
"""

from __future__ import annotations

from datetime import datetime, timedelta
from typing import Any, Optional

from fastapi import HTTPException
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from db import now_utc
from models import (
    Bet,
    BetDispute,
    BetPosition,
    BetResolutionLog,
    EntryScanLog,
    Event,
    EventBattleRound,
    EventBattleVote,
    EventHunt,
    EventHuntClaim,
    EventInterest,
    EventJoin,
    EventMusicSuggestion,
    EventMusicVote,
    EventPredictionSettings,
    EventRuntimeState,
    Order,
    PredictionRule,
    WalletGift,
)

METRIC_LABELS = {
    "entries": "entrées validées à la porte",
    "participants": "participants ayant rejoint la soirée dans l'app",
    "interested": "personnes intéressées par la soirée",
    "orders": "commandes passées (hors annulations)",
    "buyers": "personnes ayant commandé dans l'app",
    "rush": "commandes passées en une heure (meilleure heure de la soirée)",
    "suggestions": "morceaux proposés",
    "music_votes": "votes pour la musique",
    "music_voters": "personnes ayant voté pour la musique",
    "hunt_finds": "QR cachés trouvés",
    "hunters": "personnes ayant trouvé un QR caché",
    "battle_players": "joueurs de battles",
    "gifts": "cadeaux envoyés en crédits",
    "givers": "personnes ayant offert des crédits",
}


def _best_hour(times: list[datetime]) -> int:
    best = first = 0
    for last, at in enumerate(times):
        while at - times[first] >= timedelta(hours=1):
            first += 1
        best = max(best, last - first + 1)
    return best


def metric_value(db: Session, event_id: int, metric: str, *, until: Optional[datetime] = None) -> int:
    """Compteur de la soirée ; ``until`` ignore ce qui arrive après la clôture."""

    def count(what, moment, *where) -> int:
        query = db.query(func.count(what)).filter(*where)
        if until is not None:
            query = query.filter(moment <= until)
        return int(query.scalar() or 0)

    valid_order = (Order.event_id == event_id, func.upper(Order.status).notin_(["CANCELLED", "CANCELED"]))
    hunt = EventHuntClaim.hunt_id.in_(select(EventHunt.id).where(EventHunt.event_id == event_id))
    battle = EventBattleVote.round_id.in_(select(EventBattleRound.id).where(EventBattleRound.event_id == event_id))
    if metric == "entries":
        return count(EntryScanLog.id, EntryScanLog.created_at, EntryScanLog.event_id == event_id, EntryScanLog.decision == "ACCEPT")
    if metric == "participants":
        return count(EventJoin.user_id.distinct(), EventJoin.joined_at, EventJoin.event_id == event_id)
    if metric == "interested":
        return count(EventInterest.id, EventInterest.created_at, EventInterest.event_id == event_id)
    if metric == "orders":
        return count(Order.id, Order.created_at, *valid_order)
    if metric == "buyers":
        return count(Order.user_id.distinct(), Order.created_at, *valid_order)
    if metric == "rush":
        query = db.query(Order.created_at).filter(*valid_order)
        if until is not None:
            query = query.filter(Order.created_at <= until)
        return _best_hour([at for (at,) in query.order_by(Order.created_at)])
    if metric == "suggestions":
        return count(EventMusicSuggestion.id, EventMusicSuggestion.created_at, EventMusicSuggestion.event_id == event_id)
    if metric == "music_votes":
        return count(EventMusicVote.id, EventMusicVote.created_at, EventMusicVote.event_id == event_id)
    if metric == "music_voters":
        return count(EventMusicVote.user_id.distinct(), EventMusicVote.created_at, EventMusicVote.event_id == event_id)
    if metric == "hunt_finds":
        return count(EventHuntClaim.id, EventHuntClaim.claimed_at, hunt)
    if metric == "hunters":
        return count(EventHuntClaim.user_id.distinct(), EventHuntClaim.claimed_at, hunt)
    if metric == "battle_players":
        return count(EventBattleVote.user_id.distinct(), EventBattleVote.created_at, battle)
    if metric == "gifts":
        return count(WalletGift.id, WalletGift.created_at, WalletGift.event_id == event_id)
    if metric == "givers":
        return count(WalletGift.from_user_id.distinct(), WalletGift.created_at, WalletGift.event_id == event_id)
    raise HTTPException(status_code=422, detail={"reason": "invalid_rule", "message": "Unknown metric"})


def parse_rule(raw: Any) -> Optional[tuple[str, int]]:
    if raw in (None, {}):
        return None
    metric = str(raw.get("metric") or "") if isinstance(raw, dict) else ""
    threshold = raw.get("threshold") if isinstance(raw, dict) else None
    if metric not in METRIC_LABELS or not isinstance(threshold, int) or isinstance(threshold, bool) or not 1 <= threshold <= 100000:
        raise HTTPException(
            status_code=422,
            detail={"reason": "invalid_rule", "message": "metric and threshold (1-100000) required"},
        )
    return metric, threshold


def rule_text(metric: str, threshold: int) -> str:
    return (
        f"OUI si TORÈ compte au moins {threshold} {METRIC_LABELS[metric]} à la clôture du marché, "
        "sinon NON. Le résultat est calculé automatiquement."
    )


def pay_out(db: Session, bet: Bet) -> str:
    """Paie les gagnants, ou rembourse tout le monde s'il n'y en a pas."""
    from app.legacy.monolith import _apply_wallet_tx
    from app.legacy.polymarket_service_monolith import bet_total_pool, wallet_tx_key

    positions = db.scalars(select(BetPosition).where(BetPosition.bet_id == bet.id)).all()
    total_pool = bet_total_pool(bet)
    winning_pool = {"YES": bet.pool_yes_tickets, "NO": bet.pool_no_tickets}.get(bet.resolved_outcome or "", 0) or 0
    refund = winning_pool <= 0
    amounts: dict[str, int] = {}
    for position in positions:
        if refund:
            amount = position.stake_tickets
        elif position.side == bet.resolved_outcome:
            amount = int(round(position.stake_tickets * total_pool / winning_pool))
        else:
            continue
        amounts[position.user_id] = amounts.get(position.user_id, 0) + amount

    kind, prefix = ("REFUND", "BET_REFUND") if refund else ("BET_PAYOUT", "BET_PAYOUT")
    for user_id, amount in amounts.items():
        if amount > 0:
            _apply_wallet_tx(
                db,
                user_id=user_id,
                amount_tickets=amount,
                kind=kind,
                ref_type="BET",
                ref_id=str(bet.id),
                idempotency_key=wallet_tx_key(prefix, bet.id, user_id),
            )
    return "refunded" if refund else "payout_locked"


def _log(db: Session, bet: Bet, action: str, notes: str) -> None:
    db.add(BetResolutionLog(bet_id=bet.id, actor_user_id=None, action=action, outcome=bet.resolved_outcome, notes=notes))


def _is_frozen(db: Session, event_id: Optional[int]) -> bool:
    if event_id is None:
        return False
    runtime = db.query(EventRuntimeState).filter(EventRuntimeState.event_id == event_id).first()
    return ((runtime.state if runtime else "") or "").upper() == "FROZEN"


def settle_due_markets(db: Session, *, event_id: Optional[int] = None, bet_id: Optional[int] = None, limit: int = 50) -> int:
    now = now_utc()
    query = select(Bet.id).outerjoin(PredictionRule, PredictionRule.bet_id == Bet.id).where(
        ((Bet.status == "LIVE") & (Bet.deadline_at <= now) & PredictionRule.bet_id.is_not(None))
        | ((Bet.status == "RESOLVED_PENDING") & Bet.resolved_at.is_not(None))
    )
    if bet_id is not None:
        query = query.where(Bet.id == bet_id)
    elif event_id is not None:
        query = query.where(Bet.event_id == event_id)
    ids = db.scalars(query.order_by(Bet.deadline_at.asc()).limit(limit)).all()

    changed = 0
    for due_id in ids:
        bet = db.execute(
            select(Bet).where(Bet.id == due_id).with_for_update().execution_options(populate_existing=True)
        ).scalar_one_or_none()
        if bet is None or _is_frozen(db, bet.event_id):
            db.rollback()
            continue
        if bet.status == "LIVE":
            rule = db.get(PredictionRule, bet.id)
            if rule is None or bet.event_id is None or bet.deadline_at > now:
                db.rollback()
                continue
            rule.observed_value = metric_value(db, bet.event_id, rule.metric, until=bet.deadline_at)
            rule.observed_at = now
            bet.status = "RESOLVED_PENDING"
            bet.resolved_outcome = "YES" if rule.observed_value >= rule.threshold else "NO"
            bet.resolved_at = now
            _log(db, bet, "auto_resolve", f"{rule.metric}={rule.observed_value} (seuil {rule.threshold})")
            changed += 1
        if bet.status == "RESOLVED_PENDING":
            window_end = bet.resolved_at + timedelta(minutes=int(bet.dispute_window_minutes or 0))
            disputes = db.scalar(select(func.count()).select_from(BetDispute).where(BetDispute.bet_id == bet.id)) or 0
            if now >= window_end and disputes == 0 and bet.resolved_outcome in {"YES", "NO", "VOID"}:
                notes = pay_out(db, bet)
                bet.status = "FINALIZED"
                bet.finalized_at = now
                _log(db, bet, "auto_finalize", notes)
                changed += 1
        db.commit()
    return changed


def ensure_can_pick(db: Session, bet: Bet, user_id: str) -> None:
    """Le résolveur reste neutre ; le staff ne joue que si l'orga l'autorise."""
    if (bet.kind or "").upper() == "SUBJECTIVE" and bet.resolver_user_id == user_id:
        raise HTTPException(
            status_code=403,
            detail={"reason": "resolver_cannot_pick", "message": "The resolver must stay neutral"},
        )
    if bet.event_id is None:
        return
    settings = db.get(EventPredictionSettings, bet.event_id)
    if settings is None or settings.staff_can_play:
        return
    from app.legacy.monolith import _role_rank, resolve_event_role

    if db.get(Event, bet.event_id) and _role_rank(resolve_event_role(db, user_id, bet.event_id)) >= _role_rank("entry"):
        raise HTTPException(
            status_code=403,
            detail={"reason": "staff_play_off", "message": "Staff members cannot pick on this event"},
        )
