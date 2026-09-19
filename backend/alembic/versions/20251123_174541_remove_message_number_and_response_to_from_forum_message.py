"""remove_message_number_and_response_to_from_forum_message

Revision ID: 20251123_174541
Revises: 20251123_174136
Create Date: 2025-11-23 17:45:41.000000

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

# revision identifiers, used by Alembic.
revision: str = '20251123_174541'
down_revision: Union[str, None] = '20251123_174136'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    # Drop check constraints first
    op.drop_constraint('check_response_to_range', 'forum_message', type_='check')
    op.drop_constraint('check_message_number_range', 'forum_message', type_='check')
    
    # Drop columns
    op.drop_column('forum_message', 'response_to')
    op.drop_column('forum_message', 'message_number')


def downgrade() -> None:
    # Re-add columns
    op.add_column('forum_message', sa.Column('message_number', sa.Integer(), nullable=False))
    op.add_column('forum_message', sa.Column('response_to', sa.Integer(), nullable=True))
    
    # Re-add check constraints
    op.create_check_constraint(
        'check_message_number_range',
        'forum_message',
        'message_number >= 1 AND message_number <= 1000'
    )
    op.create_check_constraint(
        'check_response_to_range',
        'forum_message',
        'response_to IS NULL OR (response_to >= 1 AND response_to <= 1000)'
    )



