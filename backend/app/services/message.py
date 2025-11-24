from sqlalchemy.orm import Session, joinedload
from app.models.message import Message
from app.models.profile import Profile
from app.schemas.message import MessageCreate, MessageUpdate
from uuid import UUID
from typing import List


def create_message(db: Session, message: MessageCreate) -> Message:
    """Create a new message"""
    db_message = Message(**message.model_dump())
    db.add(db_message)
    db.commit()
    db.refresh(db_message)
    return db_message


def get_messages_by_topic(db: Session, topic_id: UUID) -> List[Message]:
    """Get all messages for a specific topic with profile information"""
    return db.query(Message).options(
        joinedload(Message.profile)
    ).filter(Message.topic_id == topic_id).order_by(Message.timestamp.asc()).all()


def get_message(db: Session, message_id: UUID) -> Message | None:
    """Get a message by ID"""
    return db.query(Message).filter(Message.id == message_id).first()


def update_message(db: Session, message_id: UUID, message_update: MessageUpdate) -> Message | None:
    """Update a message by ID"""
    message = get_message(db=db, message_id=message_id)
    if not message:
        return None
    
    message.message = message_update.message
    db.commit()
    db.refresh(message)
    return message


def delete_message(db: Session, message_id: UUID) -> bool:
    """Delete a message by ID"""
    message = get_message(db=db, message_id=message_id)
    if not message:
        return False
    
    db.delete(message)
    db.commit()
    return True

