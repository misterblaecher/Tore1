"""Votes prêts à ouvrir pour une soirée.

Chaque proposition repose sur un compteur de ``prediction_settlement_service`` :
le résultat est donc toujours calculé par TORÈ. Le seuil suit la taille de la
soirée (places, sinon les dernières soirées du même organisateur).
"""

from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
from typing import Any, Optional
from zoneinfo import ZoneInfo

from sqlalchemy.orm import Session

from db import now_utc
from models import Bet, Event
from app.services.prediction_settlement_service import metric_value

LOCAL_TZ = "Europe/Brussels"
DEFAULT_CROWD = 150
MIN_NOTICE = timedelta(minutes=5)

CLOSING_LABELS = {
    "start": "au début de la soirée",
    "hour1": "une heure après le début",
    "midnight": "à minuit",
    "end": "à la fin de la soirée",
}


@dataclass(frozen=True)
class Template:
    key: str
    category: str
    question: str
    metric: str
    closes: str
    share: float = 0.0  # part du public attendu
    fixed: Optional[int] = None  # seuil imposé, non modifiable
    modules: tuple[str, ...] = ()


_BAR = ("menu", "bar")
_MUSIC = ("music", "vote", "music_vote")
CATALOG = (
    Template("interested_start", "Affluence", "Au moins {n} personnes intéressées avant le début ?", "interested", "start", 0.2),
    Template("joined_start", "Affluence", "Au moins {n} participants dans l’app avant le début ?", "participants", "start", 0.15),
    Template("joined_end", "Affluence", "Au moins {n} participants dans l’app ce soir ?", "participants", "end", 0.4),
    Template("entries_hour1", "Affluence", "Au moins {n} entrées dès la première heure ?", "entries", "hour1", 0.25, modules=("entry",)),
    Template("entries_midnight", "Affluence", "Au moins {n} entrées avant minuit ?", "entries", "midnight", 0.5, modules=("entry",)),
    Template("entries_end", "Affluence", "Au moins {n} entrées sur toute la soirée ?", "entries", "end", 0.7, modules=("entry",)),
    Template("entries_record", "Affluence", "La barre des {n} entrées sera-t-elle franchie ?", "entries", "end", 1.0, modules=("entry",)),
    Template("sold_out", "Affluence", "La soirée fera-t-elle le plein ({n} entrées) ?", "entries", "end", modules=("entry",)),
    Template("orders_hour1", "Bar", "Au moins {n} commandes dès la première heure ?", "orders", "hour1", 0.15, modules=_BAR),
    Template("orders_midnight", "Bar", "Au moins {n} commandes avant minuit ?", "orders", "midnight", 0.4, modules=_BAR),
    Template("orders_end", "Bar", "Au moins {n} commandes sur toute la soirée ?", "orders", "end", 0.8, modules=_BAR),
    Template("rush_end", "Bar", "Un rush d’au moins {n} commandes en une heure ?", "rush", "end", 0.3, modules=_BAR),
    Template("buyers_midnight", "Bar", "Au moins {n} personnes auront commandé dans l’app avant minuit ?", "buyers", "midnight", 0.15, modules=_BAR),
    Template("buyers_end", "Bar", "Au moins {n} personnes auront commandé dans l’app ce soir ?", "buyers", "end", 0.25, modules=_BAR),
    Template("suggestions_midnight", "Musique", "Au moins {n} morceaux proposés avant minuit ?", "suggestions", "midnight", 0.1, modules=_MUSIC),
    Template("suggestions_end", "Musique", "Au moins {n} morceaux proposés ce soir ?", "suggestions", "end", 0.2, modules=_MUSIC),
    Template("music_votes_midnight", "Musique", "Au moins {n} votes pour la musique avant minuit ?", "music_votes", "midnight", 0.3, modules=_MUSIC),
    Template("music_votes_end", "Musique", "Au moins {n} votes pour la musique ce soir ?", "music_votes", "end", 0.6, modules=_MUSIC),
    Template("music_voters_end", "Musique", "Au moins {n} personnes voteront pour la musique ?", "music_voters", "end", 0.2, modules=_MUSIC),
    Template("hunt_first", "Jeux", "Un premier QR caché trouvé dès la première heure ?", "hunt_finds", "hour1", fixed=1, modules=("hunt",)),
    Template("hunt_finds_end", "Jeux", "Au moins {n} QR cachés trouvés ce soir ?", "hunt_finds", "end", 0.3, modules=("hunt",)),
    Template("hunters_end", "Jeux", "Au moins {n} chasseurs de QR ce soir ?", "hunters", "end", 0.1, modules=("hunt",)),
    Template("battle_players_midnight", "Jeux", "Au moins {n} joueurs de battles avant minuit ?", "battle_players", "midnight", 0.08, modules=("battles",)),
    Template("battle_players_end", "Jeux", "Au moins {n} joueurs de battles ce soir ?", "battle_players", "end", 0.15, modules=("battles",)),
    Template("gifts_first", "Cadeaux", "Un premier cadeau en crédits dès la première heure ?", "gifts", "hour1", fixed=1),
    Template("gifts_end", "Cadeaux", "Au moins {n} cadeaux en crédits ce soir ?", "gifts", "end", 0.1),
    Template("givers_end", "Cadeaux", "Au moins {n} personnes offriront des crédits ?", "givers", "end", 0.05),
)


def _round(value: float) -> int:
    step = 1 if value < 10 else 5 if value < 50 else 10 if value < 200 else 50
    return max(2, int(round(value / step)) * step)


def _crowd(db: Session, event: Event) -> int:
    if event.capacity:
        return int(event.capacity)
    if event.host_id:
        previous = (
            db.query(Event.id)
            .filter(Event.host_type == event.host_type, Event.host_id == event.host_id, Event.id != event.id, Event.ends_at < now_utc())
            .order_by(Event.ends_at.desc())
            .limit(3)
            .all()
        )
        counts = [count for (event_id,) in previous if (count := metric_value(db, event_id, "entries")) > 0]
        if counts:
            return round(sum(counts) / len(counts))
    return DEFAULT_CROWD


def _closings(event: Event) -> dict[str, datetime]:
    """Moments de clôture encore utiles, en UTC."""
    start, end = event.starts_at, event.ends_at
    local_start = start.replace(tzinfo=timezone.utc).astimezone(ZoneInfo(LOCAL_TZ))
    midnight = (local_start + timedelta(days=1)).replace(hour=0, minute=0, second=0, microsecond=0)
    moments = {
        "start": start,
        "hour1": start + timedelta(hours=1),
        "midnight": midnight.astimezone(timezone.utc).replace(tzinfo=None),
        "end": end,
    }
    soonest = now_utc() + MIN_NOTICE
    return {key: at for key, at in moments.items() if soonest < at <= end and (key in {"start", "end"} or at < end)}


def _module_on(event: Event, names: tuple[str, ...]) -> bool:
    modules: dict[str, Any] = event.modules_on or {}
    known = [bool(modules[name]) for name in names if name in modules]
    return any(known) or not known


def suggestions(db: Session, event: Event) -> list[dict[str, Any]]:
    closings = _closings(event)
    crowd = _crowd(db, event)
    current: dict[str, int] = {}
    open_questions = set()
    for question, deadline in db.query(Bet.question, Bet.deadline_at).filter(Bet.event_id == event.id, Bet.status == "LIVE"):
        open_questions.add((question, deadline))

    items = []
    for template in CATALOG:
        closes_at = closings.get(template.closes)
        if closes_at is None or not _module_on(event, template.modules):
            continue
        fixed = event.capacity if template.key == "sold_out" else template.fixed
        # Avec un nombre de places, « faire le plein » remplace la barre symbolique.
        if template.key == ("entries_record" if event.capacity else "sold_out"):
            continue
        if template.metric not in current:
            current[template.metric] = metric_value(db, event.id, template.metric)
        now_at = current[template.metric]
        if fixed:
            # La réponse serait déjà connue.
            if now_at >= fixed:
                continue
            threshold = int(fixed)
        else:
            threshold = _round(crowd * template.share)
            if threshold <= now_at:
                threshold = _round(now_at * 1.3 + 3)
        items.append(
            {
                "key": template.key,
                "category": template.category,
                "template": template.question,
                "question": template.question.replace("{n}", str(threshold)),
                "metric": template.metric,
                "threshold": threshold,
                "editable": not fixed,
                "current": now_at,
                "closesAt": closes_at.isoformat(),
                "closesLabel": CLOSING_LABELS[template.closes],
                "alreadyOpen": (template.question.replace("{n}", str(threshold)), closes_at) in open_questions,
            }
        )
    return items
