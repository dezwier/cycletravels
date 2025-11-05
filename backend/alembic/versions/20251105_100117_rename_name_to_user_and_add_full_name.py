"""rename_name_to_user_and_add_full_name

Revision ID: 20251105_100117
Revises: 20251105_094239
Create Date: 2025-11-05 10:01:17.000000

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

# revision identifiers, used by Alembic.
revision: str = '20251105_100117'
down_revision: Union[str, None] = '20251105_094239'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    # Rename the 'name' column to 'user' in the 'profiles' table
    op.rename_column('profiles', 'name', 'user')
    
    # Add the 'full_name' column
    op.add_column('profiles', sa.Column('full_name', sa.String(length=255), nullable=True))


def downgrade() -> None:
    # Remove the 'full_name' column
    op.drop_column('profiles', 'full_name')
    
    # Rename the 'user' column back to 'name'
    op.rename_column('profiles', 'user', 'name')

