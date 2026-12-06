"""remember which library item a ride photo came from

Revision ID: 20260927_170000
Revises: 20260927_160000
Create Date: 2026-09-27 17:00:00.000000

"""
from typing import Sequence, Union

import sqlalchemy as sa

from alembic import op

revision: str = "20260927_170000"
down_revision: Union[str, None] = "20260927_160000"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column(
        "activity_media",
        sa.Column("source_asset_id", sa.String(length=512), nullable=True),
    )


def downgrade() -> None:
    op.drop_column("activity_media", "source_asset_id")
