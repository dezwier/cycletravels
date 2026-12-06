"""ride total time including pauses

Revision ID: 20260927_160000
Revises: 20260927_150000
Create Date: 2026-09-27 16:00:00.000000

"""
from typing import Sequence, Union

import sqlalchemy as sa

from alembic import op

revision: str = "20260927_160000"
down_revision: Union[str, None] = "20260927_150000"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column("user_activity", sa.Column("elapsed_s", sa.Integer(), nullable=True))


def downgrade() -> None:
    op.drop_column("user_activity", "elapsed_s")
