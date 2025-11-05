"""update_routes_table_add_fields_and_rename

Revision ID: 20251105_173306
Revises: 20251105_160257
Create Date: 2025-11-05 17:33:06.000000

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

# revision identifiers, used by Alembic.
revision: str = '20251105_173306'
down_revision: Union[str, None] = '20251105_160257'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    # Rename startdate to time_updated using raw SQL
    op.execute('ALTER TABLE routes RENAME COLUMN startdate TO time_updated')
    
    # Change time_updated from Date to DateTime
    op.alter_column('routes', 'time_updated',
                    type_=sa.DateTime(),
                    existing_nullable=True,
                    postgresql_using='time_updated::timestamp')
    
    # Add new columns
    op.add_column('routes', sa.Column('gpx_url', sa.String(length=500), nullable=True))
    op.add_column('routes', sa.Column('latitude', sa.Float(), nullable=True))
    op.add_column('routes', sa.Column('longitude', sa.Float(), nullable=True))
    op.add_column('routes', sa.Column('category', sa.String(length=100), nullable=True))


def downgrade() -> None:
    # Remove new columns
    op.drop_column('routes', 'category')
    op.drop_column('routes', 'longitude')
    op.drop_column('routes', 'latitude')
    op.drop_column('routes', 'gpx_url')
    
    # Change time_updated back to Date
    op.alter_column('routes', 'time_updated',
                    type_=sa.Date(),
                    existing_nullable=True,
                    postgresql_using='time_updated::date')
    
    # Rename time_updated back to startdate using raw SQL
    op.execute('ALTER TABLE routes RENAME COLUMN time_updated TO startdate')

