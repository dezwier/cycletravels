"""add country_code to user_activity

Revision ID: 20260919_150000
Revises: 20260919_120000
Create Date: 2026-09-19 15:00:00.000000

"""
from typing import Sequence, Union

import sqlalchemy as sa

from alembic import op

revision: str = "20260919_150000"
down_revision: Union[str, None] = "20260919_120000"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column("user_activity", sa.Column("country_code", sa.String(length=2), nullable=True))
    op.create_index("ix_user_activity_country_code", "user_activity", ["country_code"])


def downgrade() -> None:
    op.drop_index("ix_user_activity_country_code", table_name="user_activity")
    op.drop_column("user_activity", "country_code")
