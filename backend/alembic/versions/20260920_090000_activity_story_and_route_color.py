"""link activities to stories and add story route_color

Revision ID: 20260920_090000
Revises: 20260919_150000
Create Date: 2026-09-20 09:00:00.000000

"""
from typing import Sequence, Union

import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

from alembic import op

revision: str = "20260920_090000"
down_revision: Union[str, None] = "20260919_150000"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column("stories", sa.Column("route_color", sa.String(length=7), nullable=True))
    op.add_column(
        "user_activity",
        sa.Column("story_id", postgresql.UUID(as_uuid=True), nullable=True),
    )
    op.create_index("ix_user_activity_story_id", "user_activity", ["story_id"])
    op.create_foreign_key(
        "user_activity_story_id_fkey",
        "user_activity",
        "stories",
        ["story_id"],
        ["id"],
        ondelete="SET NULL",
    )


def downgrade() -> None:
    op.drop_constraint("user_activity_story_id_fkey", "user_activity", type_="foreignkey")
    op.drop_index("ix_user_activity_story_id", table_name="user_activity")
    op.drop_column("user_activity", "story_id")
    op.drop_column("stories", "route_color")
