"""Relie chaque comité de l'app à sa structure du Forum."""

import sqlalchemy as sa
from alembic import op


revision = "0032_committee_structure_link"
down_revision = "0031_product_roadmap_v2"
branch_labels = None
depends_on = None

_INDEX = "ix_committees_organization_id"


def _columns() -> set[str]:
    return {column["name"] for column in sa.inspect(op.get_bind()).get_columns("committees")}


def upgrade() -> None:
    # La révision 0001 crée les bases neuves depuis les modèles courants.
    if "organization_id" in _columns():
        return
    op.add_column("committees", sa.Column("organization_id", sa.Integer(), nullable=True))
    op.create_index(_INDEX, "committees", ["organization_id"], unique=True)
    if op.get_bind().dialect.name != "sqlite":
        op.create_foreign_key(
            "fk_committees_organization_id", "committees", "organizations", ["organization_id"], ["id"]
        )


def downgrade() -> None:
    # SQLite (développement) ne sait pas retirer une colonne portant une clé
    # étrangère : on l'y laisse, vide de sens pour les versions précédentes.
    if op.get_bind().dialect.name == "sqlite" or "organization_id" not in _columns():
        return
    op.execute("ALTER TABLE committees DROP CONSTRAINT IF EXISTS fk_committees_organization_id")
    op.execute("ALTER TABLE committees DROP CONSTRAINT IF EXISTS committees_organization_id_fkey")
    op.drop_index(_INDEX, table_name="committees")
    op.drop_column("committees", "organization_id")
