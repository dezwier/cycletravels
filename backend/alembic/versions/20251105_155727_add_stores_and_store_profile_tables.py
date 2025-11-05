"""add_stores_and_store_profile_tables

Revision ID: 20251105_155727
Revises: 20251105_100117
Create Date: 2025-11-05 15:57:27.000000

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

# revision identifiers, used by Alembic.
revision: str = '20251105_155727'
down_revision: Union[str, None] = '20251105_100117'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    # Create stores table
    op.create_table(
        'stores',
        sa.Column('id', postgresql.UUID(as_uuid=True), primary_key=True, nullable=False),
        sa.Column('title', sa.String(length=255), nullable=False),
        sa.Column('summary', sa.Text(), nullable=True),
        sa.Column('text', sa.Text(), nullable=True),
        sa.Column('time_updated', sa.DateTime(), nullable=False, server_default=sa.func.now()),
        sa.Column('latitude', sa.Float(), nullable=False),
        sa.Column('longitude', sa.Float(), nullable=False),
        sa.Column('route_id', postgresql.UUID(as_uuid=True), nullable=True),
        sa.ForeignKeyConstraint(['route_id'], ['routes.id'], ),
        sa.PrimaryKeyConstraint('id')
    )
    op.create_index(op.f('ix_stores_id'), 'stores', ['id'], unique=False)
    
    # Create store_profile link table
    op.create_table(
        'store_profile',
        sa.Column('store_id', postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column('profile_id', postgresql.UUID(as_uuid=True), nullable=False),
        sa.ForeignKeyConstraint(['profile_id'], ['profiles.id'], ),
        sa.ForeignKeyConstraint(['store_id'], ['stores.id'], ),
        sa.PrimaryKeyConstraint('store_id', 'profile_id')
    )


def downgrade() -> None:
    # Drop store_profile table
    op.drop_table('store_profile')
    
    # Drop stores table
    op.drop_index(op.f('ix_stores_id'), table_name='stores')
    op.drop_table('stores')

