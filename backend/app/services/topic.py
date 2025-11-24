from sqlalchemy.orm import Session
from sqlalchemy import func
from app.models.topic import Topic
from app.models.message import Message
from app.models.forum import Forum
from app.schemas.topic import TopicCreate
from typing import List
from uuid import UUID


def create_topic(db: Session, topic: TopicCreate) -> Topic:
    """Create a new topic"""
    db_topic = Topic(**topic.model_dump())
    db.add(db_topic)
    db.commit()
    db.refresh(db_topic)
    return db_topic


def get_topics_by_forum(db: Session, forum_id: UUID) -> List[Topic]:
    """Get all topics for a specific forum"""
    return db.query(Topic).filter(Topic.forum_id == forum_id).all()


def get_topics_by_forum_with_message_count(db: Session, forum_id: UUID) -> List[dict]:
    """Get all topics for a specific forum with message counts"""
    topics = db.query(
        Topic,
        func.count(Message.id).label('message_count')
    ).outerjoin(
        Message, Topic.id == Message.topic_id
    ).filter(
        Topic.forum_id == forum_id
    ).group_by(Topic.id).all()
    
    result = []
    for topic, message_count in topics:
        topic_dict = {
            'id': str(topic.id),
            'title': topic.title,
            'description': topic.description,
            'timestamp_opened': topic.timestamp_opened.isoformat(),
            'forum_id': str(topic.forum_id),
            'message_count': message_count or 0
        }
        result.append(topic_dict)
    
    return result


def get_topic(db: Session, topic_id: UUID) -> Topic | None:
    """Get a topic by ID"""
    return db.query(Topic).filter(Topic.id == topic_id).first()


def get_recent_topics_with_forum_info(db: Session, limit: int = 10) -> List[dict]:
    """Get recent topics sorted by most recent message timestamp with forum info and message counts"""
    topics = db.query(
        Topic,
        Forum.title.label('forum_title'),
        func.count(Message.id).label('message_count'),
        func.coalesce(func.max(Message.timestamp), Topic.timestamp_opened).label('most_recent_message_time')
    ).join(
        Forum, Topic.forum_id == Forum.id
    ).outerjoin(
        Message, Topic.id == Message.topic_id
    ).group_by(
        Topic.id, Forum.title
    ).order_by(
        func.coalesce(func.max(Message.timestamp), Topic.timestamp_opened).desc()
    ).limit(limit).all()
    
    result = []
    for topic, forum_title, message_count, _ in topics:
        topic_dict = {
            'id': str(topic.id),
            'title': topic.title,
            'description': topic.description,
            'timestamp_opened': topic.timestamp_opened.isoformat(),
            'forum_id': str(topic.forum_id),
            'forum_title': forum_title,
            'message_count': message_count or 0
        }
        result.append(topic_dict)
    
    return result

