"""add_image_url_to_stories

Revision ID: 20251105_173545
Revises: 20251105_173306
Create Date: 2025-11-05 17:35:45.000000

"""
from typing import Sequence, Union

import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision: str = '20251105_173545'
down_revision: Union[str, None] = '20251105_173306'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    # Add image_url column to stories table
    op.add_column('stories', sa.Column('image_url', sa.String(length=500), nullable=True))


def downgrade() -> None:
    # Remove image_url column from stories table
    op.drop_column('stories', 'image_url')

