"""add_forum_topic_and_message_tables

Revision ID: 20251123_174136
Revises: 20251105_173546
Create Date: 2025-11-23 17:41:36.000000

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

# revision identifiers, used by Alembic.
revision: str = '20251123_174136'
down_revision: Union[str, None] = '20251105_173546'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    # Create forum table
    op.create_table(
        'forum',
        sa.Column('id', postgresql.UUID(as_uuid=True), primary_key=True, nullable=False),
        sa.Column('title', sa.String(length=255), nullable=False),
        sa.Column('description', sa.Text(), nullable=True),
        sa.Column('date_opened', sa.Date(), nullable=False),
        sa.PrimaryKeyConstraint('id')
    )
    op.create_index(op.f('ix_forum_id'), 'forum', ['id'], unique=False)
    
    # Create forum_topic table
    op.create_table(
        'forum_topic',
        sa.Column('id', postgresql.UUID(as_uuid=True), primary_key=True, nullable=False),
        sa.Column('title', sa.String(length=255), nullable=False),
        sa.Column('description', sa.Text(), nullable=True),
        sa.Column('timestamp_opened', sa.DateTime(), nullable=False, server_default=sa.func.now()),
        sa.Column('forum_id', postgresql.UUID(as_uuid=True), nullable=False),
        sa.ForeignKeyConstraint(['forum_id'], ['forum.id'], ),
        sa.PrimaryKeyConstraint('id')
    )
    op.create_index(op.f('ix_forum_topic_id'), 'forum_topic', ['id'], unique=False)
    op.create_index(op.f('ix_forum_topic_forum_id'), 'forum_topic', ['forum_id'], unique=False)
    
    # Create forum_message table
    op.create_table(
        'forum_message',
        sa.Column('id', postgresql.UUID(as_uuid=True), primary_key=True, nullable=False),
        sa.Column('message', sa.Text(), nullable=False),
        sa.Column('timestamp', sa.DateTime(), nullable=False, server_default=sa.func.now()),
        sa.Column('message_number', sa.Integer(), nullable=False),
        sa.Column('response_to', sa.Integer(), nullable=True),
        sa.Column('profile_id', postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column('topic_id', postgresql.UUID(as_uuid=True), nullable=False),
        sa.ForeignKeyConstraint(['profile_id'], ['profiles.id'], ),
        sa.ForeignKeyConstraint(['topic_id'], ['forum_topic.id'], ),
        sa.CheckConstraint('message_number >= 1 AND message_number <= 1000', name='check_message_number_range'),
        sa.CheckConstraint('response_to IS NULL OR (response_to >= 1 AND response_to <= 1000)', name='check_response_to_range'),
        sa.PrimaryKeyConstraint('id')
    )
    op.create_index(op.f('ix_forum_message_id'), 'forum_message', ['id'], unique=False)
    op.create_index(op.f('ix_forum_message_profile_id'), 'forum_message', ['profile_id'], unique=False)
    op.create_index(op.f('ix_forum_message_topic_id'), 'forum_message', ['topic_id'], unique=False)


def downgrade() -> None:
    # Drop forum_message table
    op.drop_index(op.f('ix_forum_message_topic_id'), table_name='forum_message')
    op.drop_index(op.f('ix_forum_message_profile_id'), table_name='forum_message')
    op.drop_index(op.f('ix_forum_message_id'), table_name='forum_message')
    op.drop_table('forum_message')
    
    # Drop forum_topic table
    op.drop_index(op.f('ix_forum_topic_forum_id'), table_name='forum_topic')
    op.drop_index(op.f('ix_forum_topic_id'), table_name='forum_topic')
    op.drop_table('forum_topic')
    
    # Drop forum table
    op.drop_index(op.f('ix_forum_id'), table_name='forum')
    op.drop_table('forum')

