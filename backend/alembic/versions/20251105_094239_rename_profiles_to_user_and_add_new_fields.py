"""rename_profiles_to_user_and_add_new_fields

Revision ID: 20251105_094239
Revises: 
Create Date: 2025-11-05 09:42:39.000000

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

# revision identifiers, used by Alembic.
revision: str = '20251105_094239'
down_revision: Union[str, None] = None
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    # Rename the table from 'profiles' to 'user'
    op.rename_table('profiles', 'user')
    
    # Add new columns
    op.add_column('user', sa.Column('days_ridden', sa.Integer(), nullable=False, server_default='0'))
    op.add_column('user', sa.Column('tiles_done', sa.Integer(), nullable=False, server_default='0'))
    op.add_column('user', sa.Column('location', sa.String(length=255), nullable=True))
    
    # Update foreign key constraints in route_profile table
    # Find and drop the existing foreign key constraint
    conn = op.get_bind()
    inspector = sa.inspect(conn)
    route_profile_fks = [fk['name'] for fk in inspector.get_foreign_keys('route_profile') 
                        if 'profile_id' in fk.get('constrained_columns', [])]
    for fk_name in route_profile_fks:
        op.drop_constraint(fk_name, 'route_profile', type_='foreignkey')
    op.create_foreign_key('route_profile_profile_id_fkey', 'route_profile', 'user', ['profile_id'], ['id'])
    
    # Update foreign key constraints in guide_profile table
    # Find and drop the existing foreign key constraint
    guide_profile_fks = [fk['name'] for fk in inspector.get_foreign_keys('guide_profile') 
                         if 'profile_id' in fk.get('constrained_columns', [])]
    for fk_name in guide_profile_fks:
        op.drop_constraint(fk_name, 'guide_profile', type_='foreignkey')
    op.create_foreign_key('guide_profile_profile_id_fkey', 'guide_profile', 'user', ['profile_id'], ['id'])


def downgrade() -> None:
    # Revert foreign key constraints in guide_profile table
    conn = op.get_bind()
    inspector = sa.inspect(conn)
    guide_profile_fks = [fk['name'] for fk in inspector.get_foreign_keys('guide_profile') 
                         if 'profile_id' in fk.get('constrained_columns', [])]
    for fk_name in guide_profile_fks:
        op.drop_constraint(fk_name, 'guide_profile', type_='foreignkey')
    op.create_foreign_key('guide_profile_profile_id_fkey', 'guide_profile', 'profiles', ['profile_id'], ['id'])
    
    # Revert foreign key constraints in route_profile table
    route_profile_fks = [fk['name'] for fk in inspector.get_foreign_keys('route_profile') 
                        if 'profile_id' in fk.get('constrained_columns', [])]
    for fk_name in route_profile_fks:
        op.drop_constraint(fk_name, 'route_profile', type_='foreignkey')
    op.create_foreign_key('route_profile_profile_id_fkey', 'route_profile', 'profiles', ['profile_id'], ['id'])
    
    # Remove new columns
    op.drop_column('user', 'location')
    op.drop_column('user', 'tiles_done')
    op.drop_column('user', 'days_ridden')
    
    # Rename the table back from 'user' to 'profiles'
    op.rename_table('user', 'profiles')

