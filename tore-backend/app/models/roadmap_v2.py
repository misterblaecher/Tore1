"""Tables ajoutées par la roadmap produit V2."""

from datetime import datetime
from typing import Optional

from sqlalchemy import Boolean, DateTime, Float, ForeignKey, Integer, String, Text, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column

from db import Base, now_utc


class EventInterest(Base):
    """« Ça m'intéresse » : une soirée sauvegardée par un utilisateur."""

    __tablename__ = "event_interests"
    __table_args__ = (UniqueConstraint("event_id", "user_id", name="uq_event_interest_user"),)

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    event_id: Mapped[int] = mapped_column(ForeignKey("events.id"), index=True)
    user_id: Mapped[str] = mapped_column(ForeignKey("app_users.id"), index=True)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=now_utc)


class PredictionRule(Base):
    """Règle qui résout un marché objectif à partir des données TORÈ."""

    __tablename__ = "prediction_rules"

    bet_id: Mapped[int] = mapped_column(ForeignKey("polymarket_bets.id"), primary_key=True)
    metric: Mapped[str] = mapped_column(String(32))
    threshold: Mapped[int] = mapped_column(Integer)
    observed_value: Mapped[Optional[int]] = mapped_column(Integer, nullable=True)
    observed_at: Mapped[Optional[datetime]] = mapped_column(DateTime, nullable=True)


class EventPredictionSettings(Base):
    __tablename__ = "event_prediction_settings"

    event_id: Mapped[int] = mapped_column(ForeignKey("events.id"), primary_key=True)
    staff_can_play: Mapped[bool] = mapped_column(Boolean, default=True)
    updated_by_user_id: Mapped[Optional[str]] = mapped_column(String, nullable=True)
    updated_at: Mapped[datetime] = mapped_column(DateTime, default=now_utc)


class SafetyLocationShare(Base):
    """Dernière position partagée avec son binôme. Aucun historique conservé."""

    __tablename__ = "safety_location_shares"
    __table_args__ = (UniqueConstraint("event_id", "user_id", name="uq_safety_location_share_user"),)

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    event_id: Mapped[int] = mapped_column(ForeignKey("events.id"), index=True)
    user_id: Mapped[str] = mapped_column(ForeignKey("app_users.id"), index=True)
    lat: Mapped[float] = mapped_column(Float)
    lng: Mapped[float] = mapped_column(Float)
    updated_at: Mapped[datetime] = mapped_column(DateTime, default=now_utc)
    expires_at: Mapped[datetime] = mapped_column(DateTime, index=True)


class MapPoint(Base):
    """Point utile : eau, toilettes, rendez-vous… (global si event_id est vide)."""

    __tablename__ = "map_points"

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    event_id: Mapped[Optional[int]] = mapped_column(ForeignKey("events.id"), nullable=True, index=True)
    kind: Mapped[str] = mapped_column(String(24), index=True)
    name: Mapped[str] = mapped_column(String(120))
    note: Mapped[Optional[str]] = mapped_column(String(280), nullable=True)
    lat: Mapped[float] = mapped_column(Float)
    lng: Mapped[float] = mapped_column(Float)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True, index=True)
    created_by: Mapped[Optional[str]] = mapped_column(String(120), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=now_utc)
    updated_at: Mapped[datetime] = mapped_column(DateTime, default=now_utc)


class ContentReport(Base):
    __tablename__ = "content_reports"
    __table_args__ = (
        UniqueConstraint("reporter_user_id", "target_type", "target_id", name="uq_content_report_once"),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    organization_id: Mapped[int] = mapped_column(ForeignKey("organizations.id"), index=True)
    target_type: Mapped[str] = mapped_column(String(24), index=True)
    target_id: Mapped[int] = mapped_column(Integer, index=True)
    reporter_user_id: Mapped[str] = mapped_column(ForeignKey("app_users.id"), index=True)
    reason: Mapped[str] = mapped_column(String(32))
    details: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    status: Mapped[str] = mapped_column(String(16), default="OPEN", index=True)
    resolution_note: Mapped[Optional[str]] = mapped_column(String(500), nullable=True)
    handled_by: Mapped[Optional[str]] = mapped_column(String(120), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=now_utc, index=True)
    handled_at: Mapped[Optional[datetime]] = mapped_column(DateTime, nullable=True)


class RewardPerk(Base):
    """Avantage non financier offert par un bar ou une structure."""

    __tablename__ = "reward_perks"

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    bar_id: Mapped[Optional[int]] = mapped_column(ForeignKey("bars.id"), nullable=True, index=True)
    organization_id: Mapped[Optional[int]] = mapped_column(ForeignKey("organizations.id"), nullable=True, index=True)
    title: Mapped[str] = mapped_column(String(120))
    description: Mapped[Optional[str]] = mapped_column(String(500), nullable=True)
    min_level: Mapped[int] = mapped_column(Integer, default=1)
    stock: Mapped[Optional[int]] = mapped_column(Integer, nullable=True)
    ends_at: Mapped[Optional[datetime]] = mapped_column(DateTime, nullable=True)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True, index=True)
    created_by: Mapped[str] = mapped_column(String(120))
    created_at: Mapped[datetime] = mapped_column(DateTime, default=now_utc)


class RewardClaim(Base):
    __tablename__ = "reward_claims"
    __table_args__ = (UniqueConstraint("perk_id", "user_id", name="uq_reward_claim_user"),)

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    perk_id: Mapped[int] = mapped_column(ForeignKey("reward_perks.id"), index=True)
    user_id: Mapped[str] = mapped_column(ForeignKey("app_users.id"), index=True)
    code: Mapped[str] = mapped_column(String(16), unique=True)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=now_utc)
    used_at: Mapped[Optional[datetime]] = mapped_column(DateTime, nullable=True)
    used_by: Mapped[Optional[str]] = mapped_column(String(120), nullable=True)


class BaptemeSupervisor(Base):
    __tablename__ = "committee_bapteme_supervisors"

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    campaign_id: Mapped[int] = mapped_column(ForeignKey("committee_bapteme_campaigns.id"), index=True)
    slot_id: Mapped[Optional[int]] = mapped_column(ForeignKey("committee_bapteme_slots.id"), nullable=True, index=True)
    name: Mapped[str] = mapped_column(String(180))
    role: Mapped[str] = mapped_column(String(80), default="Encadrant")
    created_at: Mapped[datetime] = mapped_column(DateTime, default=now_utc)


class BaptemeAttendance(Base):
    __tablename__ = "committee_bapteme_attendance"
    __table_args__ = (UniqueConstraint("invite_id", "slot_id", name="uq_committee_bapteme_attendance"),)

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    slot_id: Mapped[int] = mapped_column(ForeignKey("committee_bapteme_slots.id"), index=True)
    invite_id: Mapped[int] = mapped_column(ForeignKey("committee_bapteme_invites.id"), index=True)
    status: Mapped[str] = mapped_column(String(16))
    marked_by: Mapped[str] = mapped_column(String(120))
    marked_at: Mapped[datetime] = mapped_column(DateTime, default=now_utc)


class BaptemeChecklistItem(Base):
    __tablename__ = "committee_bapteme_checklist"

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    campaign_id: Mapped[int] = mapped_column(ForeignKey("committee_bapteme_campaigns.id"), index=True)
    label: Mapped[str] = mapped_column(String(240))
    done_at: Mapped[Optional[datetime]] = mapped_column(DateTime, nullable=True)
    done_by: Mapped[Optional[str]] = mapped_column(String(120), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=now_utc)


ROADMAP_V2_MODELS = (
    EventInterest,
    PredictionRule,
    EventPredictionSettings,
    SafetyLocationShare,
    MapPoint,
    ContentReport,
    RewardPerk,
    RewardClaim,
    BaptemeSupervisor,
    BaptemeAttendance,
    BaptemeChecklistItem,
)
