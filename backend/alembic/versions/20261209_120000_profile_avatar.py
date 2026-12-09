"""Profiles: a shared avatar instead of an uploaded photo (learnfromdata shared/account/SPEC.md, Avatars).

Adds ``profiles.avatar`` (an id ``a01`` .. ``a24``, null until the rider picks one) and drops
``profiles.image_url``. Riders without an avatar get a fixed fallback from their id.

Revision ID: 20261209_120000
Revises: 20261208_150000
"""

import sqlalchemy as sa

from alembic import op

revision = "20261209_120000"
down_revision = "20261208_150000"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("profiles", sa.Column("avatar", sa.String(length=8), nullable=True))
    op.drop_column("profiles", "image_url")


def downgrade() -> None:
    op.add_column("profiles", sa.Column("image_url", sa.String(length=500), nullable=True))
    op.drop_column("profiles", "avatar")
