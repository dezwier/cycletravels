"""remember the order of photos on a ride

Revision ID: 20260928_190000
Revises: 20260927_170000
Create Date: 2026-09-28 19:00:00.000000

"""
from typing import Sequence, Union

import sqlalchemy as sa

from alembic import op

revision: str = "20260928_190000"
down_revision: Union[str, None] = "20260927_170000"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column(
        "activity_media",
        sa.Column(
            "sort_order",
            sa.Integer(),
            nullable=False,
            server_default="0",
        ),
    )
    op.create_index(
        "ix_activity_media_sort_order",
        "activity_media",
        ["sort_order"],
    )


def downgrade() -> None:
    op.drop_index("ix_activity_media_sort_order", table_name="activity_media")
    op.drop_column("activity_media", "sort_order")
