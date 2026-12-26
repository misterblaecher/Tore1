"""Garde le style de page choisi à la création d'une soirée."""

import sqlalchemy as sa
from alembic import op


revision = "0033_event_page_theme"
down_revision = "0032_committee_structure_link"
branch_labels = None
depends_on = None


def _has_column() -> bool:
    return "page_theme" in {column["name"] for column in sa.inspect(op.get_bind()).get_columns("event_manager_settings")}


def upgrade() -> None:
    # La révision 0001 crée les bases neuves depuis les modèles courants.
    if not _has_column():
        op.add_column("event_manager_settings", sa.Column("page_theme", sa.String(32), nullable=True))


def downgrade() -> None:
    if _has_column():
        op.drop_column("event_manager_settings", "page_theme")
