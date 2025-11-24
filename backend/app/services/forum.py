from sqlalchemy.orm import Session
from app.models.forum import Forum
from typing import List
from uuid import UUID


def get_all_forums(db: Session) -> List[Forum]:
    """Get all forums"""
    return db.query(Forum).all()


def get_forum(db: Session, forum_id: UUID) -> Forum | None:
    """Get a forum by ID"""
    return db.query(Forum).filter(Forum.id == forum_id).first()

