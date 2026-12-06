"""profiles sign in through Firebase: store the uid, password hash optional

The hash column stays (nullable) so scripts/import_firebase_users.py can move
existing passwords into Firebase. No data is removed.

Revision ID: 20261204_150000
Revises: 20260928_190000
Create Date: 2026-12-04 15:00:00.000000

"""
from typing import Sequence, Union

import sqlalchemy as sa

from alembic import op

revision: str = "20261204_150000"
down_revision: Union[str, None] = "20260928_190000"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column("profiles", sa.Column("firebase_uid", sa.String(length=128), nullable=True))
    op.create_index("ix_profiles_firebase_uid", "profiles", ["firebase_uid"], unique=True)
    op.alter_column("profiles", "hashed_password", existing_type=sa.String(length=255), nullable=True)


def downgrade() -> None:
    op.alter_column("profiles", "hashed_password", existing_type=sa.String(length=255), nullable=False)
    op.drop_index("ix_profiles_firebase_uid", table_name="profiles")
    op.drop_column("profiles", "firebase_uid")
