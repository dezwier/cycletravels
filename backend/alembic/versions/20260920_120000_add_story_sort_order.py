"""add sort_order to stories

Revision ID: 20260920_120000
Revises: 20260920_090000
Create Date: 2026-09-20 12:00:00.000000

"""
from typing import Sequence, Union

import sqlalchemy as sa

from alembic import op

revision: str = "20260920_120000"
down_revision: Union[str, None] = "20260920_090000"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column("stories", sa.Column("sort_order", sa.Integer(), nullable=True))
    op.create_index("ix_stories_sort_order", "stories", ["sort_order"])


def downgrade() -> None:
    op.drop_index("ix_stories_sort_order", table_name="stories")
    op.drop_column("stories", "sort_order")
