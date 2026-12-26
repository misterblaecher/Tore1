"""XP, niveaux et badges.

Tout est recalculé à partir des participations réelles : rien à créditer,
donc aucun doublon possible, et une participation annulée disparaît.

Les boissons et les commandes ne donnent ni XP ni badge : TORÈ ne
récompense pas la consommation d'alcool.
"""

from __future__ import annotations

from sqlalchemy import func
from sqlalchemy.orm import Session

from models import (
    BattleJoin,
    BetPosition,
    Event,
    EventHuntClaim,
    EventJoin,
    EventMusicVote,
    EventSafetyBuddy,
    OrganizationMembership,
)

# code -> (libellé, XP par unité, plafond d'unités comptées)
SOURCES = {
    "events": ("Soirées rejointes", 20, 500),
    "hosts": ("Organisateurs différents", 15, 100),
    "markets": ("Marchés joués", 5, 200),
    "hunts": ("Chasses au trésor", 10, 200),
    "battles": ("Battles", 10, 200),
    "music": ("Soirées où tu as voté la musique", 5, 200),
    "structures": ("Structures suivies", 5, 10),
    "buddy": ("Soirées avec un binôme", 10, 200),
}

# code, libellé, description, source, objectif
BADGES = (
    ("first_night", "Première soirée", "Rejoindre une première soirée", "events", 1),
    ("regular", "Habitué", "Rejoindre 10 soirées", "events", 10),
    ("pillar", "Pilier", "Rejoindre 50 soirées", "events", 50),
    ("explorer", "Explorateur", "Tester 5 organisateurs différents", "hosts", 5),
    ("oracle", "Oracle", "Jouer sur 10 marchés", "markets", 10),
    ("hunter", "Chasseur", "Valider 5 points de chasse", "hunts", 5),
    ("fighter", "Challenger", "Participer à 5 battles", "battles", 5),
    ("dj", "Oreille d'or", "Voter la musique dans 5 soirées", "music", 5),
    ("guardian", "Bon binôme", "Choisir un binôme dans 3 soirées", "buddy", 3),
)


def level_floor(level: int) -> int:
    """XP nécessaire pour atteindre un niveau : 0, 100, 300, 600, 1000…"""
    return 50 * level * (level - 1)


def level_for(xp: int) -> int:
    level = 1
    while level_floor(level + 1) <= xp:
        level += 1
    return level


def counters(db: Session, user_id: str) -> dict[str, int]:
    def distinct(column, *filters) -> int:
        return int(db.query(func.count(func.distinct(column))).filter(*filters).scalar() or 0)

    hosts = (
        db.query(Event.host_type, Event.host_id, Event.bar_id)
        .join(EventJoin, EventJoin.event_id == Event.id)
        .filter(EventJoin.user_id == user_id)
        .distinct()
        .all()
    )
    return {
        "events": distinct(EventJoin.event_id, EventJoin.user_id == user_id),
        "hosts": len({(kind, host) if host else ("bar", bar) for kind, host, bar in hosts}),
        "markets": distinct(BetPosition.bet_id, BetPosition.user_id == user_id),
        "hunts": distinct(EventHuntClaim.id, EventHuntClaim.user_id == user_id),
        "battles": distinct(BattleJoin.battle_id, BattleJoin.user_id == user_id),
        "music": distinct(EventMusicVote.event_id, EventMusicVote.user_id == user_id),
        "structures": distinct(
            OrganizationMembership.organization_id,
            OrganizationMembership.user_id == user_id,
            func.upper(OrganizationMembership.status) == "ACTIVE",
        ),
        "buddy": distinct(EventSafetyBuddy.event_id, EventSafetyBuddy.user_id == user_id),
    }


def rewards_for(db: Session, user_id: str) -> dict:
    counts = counters(db, user_id)
    breakdown = [
        {"key": key, "label": label, "count": counts[key], "xp": min(counts[key], cap) * points}
        for key, (label, points, cap) in SOURCES.items()
    ]
    xp = sum(row["xp"] for row in breakdown)
    level = level_for(xp)
    return {
        "xp": xp,
        "level": level,
        "levelFloor": level_floor(level),
        "nextLevelXp": level_floor(level + 1),
        "breakdown": breakdown,
        "badges": [
            {
                "code": code,
                "label": label,
                "description": description,
                "progress": min(counts[source], target),
                "target": target,
                "earned": counts[source] >= target,
            }
            for code, label, description, source, target in BADGES
        ],
    }
