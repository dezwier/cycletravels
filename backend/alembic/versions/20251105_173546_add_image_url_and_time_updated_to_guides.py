"""add_image_url_and_time_updated_to_guides

Revision ID: 20251105_173546
Revises: 20251105_173545
Create Date: 2025-11-05 17:35:46.000000

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

# revision identifiers, used by Alembic.
revision: str = '20251105_173546'
down_revision: Union[str, None] = '20251105_173545'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    # Add time_updated column to guides table
    op.add_column('guides', sa.Column('time_updated', sa.DateTime(), nullable=False, server_default=sa.func.now()))
    
    # Add image_url column to guides table
    op.add_column('guides', sa.Column('image_url', sa.String(length=500), nullable=True))


def downgrade() -> None:
    # Remove image_url column from guides table
    op.drop_column('guides', 'image_url')
    
    # Remove time_updated column from guides table
    op.drop_column('guides', 'time_updated')

