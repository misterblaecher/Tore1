"""Tables de la roadmap produit V2."""

import sqlalchemy as sa
from alembic import op


revision = "0031_product_roadmap_v2"
down_revision = "0030_distributed_rate_limits"
branch_labels = None
depends_on = None


def _create(name: str, *columns, indexes: tuple[str, ...] = ()) -> None:
    # La révision 0001 crée les bases neuves depuis les modèles courants :
    # la table peut donc déjà exister.
    if name in sa.inspect(op.get_bind()).get_table_names():
        return
    op.create_table(name, *columns)
    for column in indexes:
        op.create_index(f"ix_{name}_{column}", name, [column])


def upgrade() -> None:
    _create(
        "event_interests",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("event_id", sa.Integer(), sa.ForeignKey("events.id"), nullable=False),
        sa.Column("user_id", sa.String(), sa.ForeignKey("app_users.id"), nullable=False),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.UniqueConstraint("event_id", "user_id", name="uq_event_interest_user"),
        indexes=("event_id", "user_id",),
    )
    _create(
        "prediction_rules",
        sa.Column("bet_id", sa.Integer(), sa.ForeignKey("polymarket_bets.id"), primary_key=True),
        sa.Column("metric", sa.String(32), nullable=False),
        sa.Column("threshold", sa.Integer(), nullable=False),
        sa.Column("observed_value", sa.Integer(), nullable=True),
        sa.Column("observed_at", sa.DateTime(), nullable=True),
    )
    _create(
        "event_prediction_settings",
        sa.Column("event_id", sa.Integer(), sa.ForeignKey("events.id"), primary_key=True),
        sa.Column("staff_can_play", sa.Boolean(), nullable=False),
        sa.Column("updated_by_user_id", sa.String(), nullable=True),
        sa.Column("updated_at", sa.DateTime(), nullable=False),
    )
    _create(
        "safety_location_shares",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("event_id", sa.Integer(), sa.ForeignKey("events.id"), nullable=False),
        sa.Column("user_id", sa.String(), sa.ForeignKey("app_users.id"), nullable=False),
        sa.Column("lat", sa.Float(), nullable=False),
        sa.Column("lng", sa.Float(), nullable=False),
        sa.Column("updated_at", sa.DateTime(), nullable=False),
        sa.Column("expires_at", sa.DateTime(), nullable=False),
        sa.UniqueConstraint("event_id", "user_id", name="uq_safety_location_share_user"),
        indexes=("event_id", "expires_at", "user_id",),
    )
    _create(
        "map_points",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("event_id", sa.Integer(), sa.ForeignKey("events.id"), nullable=True),
        sa.Column("kind", sa.String(24), nullable=False),
        sa.Column("name", sa.String(120), nullable=False),
        sa.Column("note", sa.String(280), nullable=True),
        sa.Column("lat", sa.Float(), nullable=False),
        sa.Column("lng", sa.Float(), nullable=False),
        sa.Column("is_active", sa.Boolean(), nullable=False),
        sa.Column("created_by", sa.String(120), nullable=True),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.Column("updated_at", sa.DateTime(), nullable=False),
        indexes=("event_id", "is_active", "kind",),
    )
    _create(
        "content_reports",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("organization_id", sa.Integer(), sa.ForeignKey("organizations.id"), nullable=False),
        sa.Column("target_type", sa.String(24), nullable=False),
        sa.Column("target_id", sa.Integer(), nullable=False),
        sa.Column("reporter_user_id", sa.String(), sa.ForeignKey("app_users.id"), nullable=False),
        sa.Column("reason", sa.String(32), nullable=False),
        sa.Column("details", sa.Text(), nullable=True),
        sa.Column("status", sa.String(16), nullable=False),
        sa.Column("resolution_note", sa.String(500), nullable=True),
        sa.Column("handled_by", sa.String(120), nullable=True),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.Column("handled_at", sa.DateTime(), nullable=True),
        sa.UniqueConstraint("reporter_user_id", "target_type", "target_id", name="uq_content_report_once"),
        indexes=("created_at", "organization_id", "reporter_user_id", "status", "target_id", "target_type",),
    )
    _create(
        "reward_perks",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("bar_id", sa.Integer(), sa.ForeignKey("bars.id"), nullable=True),
        sa.Column("organization_id", sa.Integer(), sa.ForeignKey("organizations.id"), nullable=True),
        sa.Column("title", sa.String(120), nullable=False),
        sa.Column("description", sa.String(500), nullable=True),
        sa.Column("min_level", sa.Integer(), nullable=False),
        sa.Column("stock", sa.Integer(), nullable=True),
        sa.Column("ends_at", sa.DateTime(), nullable=True),
        sa.Column("is_active", sa.Boolean(), nullable=False),
        sa.Column("created_by", sa.String(120), nullable=False),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        indexes=("bar_id", "is_active", "organization_id",),
    )
    _create(
        "reward_claims",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("perk_id", sa.Integer(), sa.ForeignKey("reward_perks.id"), nullable=False),
        sa.Column("user_id", sa.String(), sa.ForeignKey("app_users.id"), nullable=False),
        sa.Column("code", sa.String(16), nullable=False, unique=True),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.Column("used_at", sa.DateTime(), nullable=True),
        sa.Column("used_by", sa.String(120), nullable=True),
        sa.UniqueConstraint("perk_id", "user_id", name="uq_reward_claim_user"),
        indexes=("perk_id", "user_id",),
    )
    _create(
        "committee_bapteme_supervisors",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("campaign_id", sa.Integer(), sa.ForeignKey("committee_bapteme_campaigns.id"), nullable=False),
        sa.Column("slot_id", sa.Integer(), sa.ForeignKey("committee_bapteme_slots.id"), nullable=True),
        sa.Column("name", sa.String(180), nullable=False),
        sa.Column("role", sa.String(80), nullable=False),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        indexes=("campaign_id", "slot_id",),
    )
    _create(
        "committee_bapteme_attendance",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("slot_id", sa.Integer(), sa.ForeignKey("committee_bapteme_slots.id"), nullable=False),
        sa.Column("invite_id", sa.Integer(), sa.ForeignKey("committee_bapteme_invites.id"), nullable=False),
        sa.Column("status", sa.String(16), nullable=False),
        sa.Column("marked_by", sa.String(120), nullable=False),
        sa.Column("marked_at", sa.DateTime(), nullable=False),
        sa.UniqueConstraint("invite_id", "slot_id", name="uq_committee_bapteme_attendance"),
        indexes=("invite_id", "slot_id",),
    )
    _create(
        "committee_bapteme_checklist",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("campaign_id", sa.Integer(), sa.ForeignKey("committee_bapteme_campaigns.id"), nullable=False),
        sa.Column("label", sa.String(240), nullable=False),
        sa.Column("done_at", sa.DateTime(), nullable=True),
        sa.Column("done_by", sa.String(120), nullable=True),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        indexes=("campaign_id",),
    )


def downgrade() -> None:
    existing = set(sa.inspect(op.get_bind()).get_table_names())
    for name in (
        "committee_bapteme_checklist",
        "committee_bapteme_attendance",
        "committee_bapteme_supervisors",
        "reward_claims",
        "reward_perks",
        "content_reports",
        "map_points",
        "safety_location_shares",
        "event_prediction_settings",
        "prediction_rules",
        "event_interests",
    ):
        if name in existing:
            op.drop_table(name)
