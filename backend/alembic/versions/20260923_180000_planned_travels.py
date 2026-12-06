"""planned travels group routes the way travels group rides

Revision ID: 20260923_180000
Revises: 20260923_160000
Create Date: 2026-09-23 18:00:00.000000

"""
from typing import Sequence, Union

import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

from alembic import op

revision: str = "20260923_180000"
down_revision: Union[str, None] = "20260923_160000"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column(
        "stories",
        sa.Column("kind", sa.String(length=16), nullable=False, server_default="travel"),
    )
    op.add_column("routes", sa.Column("created_at", sa.DateTime(), nullable=True))
    op.execute("UPDATE routes SET created_at = time_updated WHERE created_at IS NULL")
    op.execute("UPDATE routes SET created_at = CURRENT_TIMESTAMP WHERE created_at IS NULL")
    op.alter_column("routes", "created_at", nullable=False)
    op.add_column(
        "routes",
        sa.Column("story_id", postgresql.UUID(as_uuid=True), nullable=True),
    )
    op.create_index("ix_routes_story_id", "routes", ["story_id"])
    op.create_foreign_key(
        "routes_story_id_fkey",
        "routes",
        "stories",
        ["story_id"],
        ["id"],
        ondelete="SET NULL",
    )


def downgrade() -> None:
    op.drop_constraint("routes_story_id_fkey", "routes", type_="foreignkey")
    op.drop_index("ix_routes_story_id", table_name="routes")
    op.drop_column("routes", "story_id")
    op.drop_column("routes", "created_at")
    op.drop_column("stories", "kind")
