"""rename_stores_to_stories

Revision ID: 20251105_160257
Revises: 20251105_155727
Create Date: 2025-11-05 16:02:57.000000

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

# revision identifiers, used by Alembic.
revision: str = '20251105_160257'
down_revision: Union[str, None] = '20251105_155727'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    # Drop old foreign key constraint first
    op.drop_constraint('store_profile_store_id_fkey', 'store_profile', type_='foreignkey')
    
    # Rename stores table to stories
    op.rename_table('stores', 'stories')
    
    # Rename store_profile table to story_profile
    op.rename_table('store_profile', 'story_profile')
    
    # Rename column from store_id to story_id in story_profile table using raw SQL
    op.execute('ALTER TABLE story_profile RENAME COLUMN store_id TO story_id')
    
    # Create new foreign key constraint pointing to stories
    op.create_foreign_key('story_profile_story_id_fkey', 'story_profile', 'stories', ['story_id'], ['id'])
    
    # Update index name
    op.drop_index(op.f('ix_stores_id'), table_name='stories')
    op.create_index(op.f('ix_stories_id'), 'stories', ['id'], unique=False)


def downgrade() -> None:
    # Revert index name
    op.drop_index(op.f('ix_stories_id'), table_name='stories')
    op.create_index(op.f('ix_stores_id'), 'stores', ['id'], unique=False)
    
    # Revert foreign key in story_profile table
    op.drop_constraint('story_profile_story_id_fkey', 'story_profile', type_='foreignkey')
    
    # Rename column back from story_id to store_id using raw SQL
    op.execute('ALTER TABLE story_profile RENAME COLUMN story_id TO store_id')
    
    # Rename story_profile table back to store_profile
    op.rename_table('story_profile', 'store_profile')
    
    # Rename stories table back to stores
    op.rename_table('stories', 'stores')
    
    # Create old foreign key constraint
    op.create_foreign_key('store_profile_store_id_fkey', 'store_profile', 'stores', ['store_id'], ['id'])

