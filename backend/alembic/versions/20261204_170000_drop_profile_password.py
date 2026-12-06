"""drop profiles.hashed_password: every profile is in Firebase now

scripts/import_firebase_users.py moved all password profiles into Firebase
(2026-12-04); Firebase holds every credential.

Revision ID: 20261204_170000
Revises: 20261204_150000
Create Date: 2026-12-04 17:00:00.000000

"""
from typing import Sequence, Union

import sqlalchemy as sa

from alembic import op

revision: str = "20261204_170000"
down_revision: Union[str, None] = "20261204_150000"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.drop_column("profiles", "hashed_password")


def downgrade() -> None:
    op.add_column("profiles", sa.Column("hashed_password", sa.String(length=255), nullable=True))
