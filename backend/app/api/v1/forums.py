from typing import Any, Dict, List
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session

from app.core.dependencies import get_current_profile, get_db
from app.models.profile import Profile
from app.schemas.forum import Forum
from app.schemas.message import Message, MessageCreate, MessageCreateRequest, MessageUpdateRequest
from app.schemas.topic import Topic, TopicCreate, TopicCreateWithMessage
from app.services.forum import get_all_forums, get_forum
from app.services.message import create_message, delete_message, get_message, get_messages_by_topic, update_message
from app.services.topic import (
    create_topic,
    get_recent_topics_with_forum_info,
    get_topic,
    get_topics_by_forum_with_message_count,
)

router = APIRouter()


@router.get("/forums", response_model=List[Forum])
def get_all_forums_endpoint(
    db: Session = Depends(get_db)
):
    """Get all forums (no authentication required)"""
    forums = get_all_forums(db=db)
    return forums


@router.get("/forums/{forum_id}", response_model=Forum)
def get_forum_endpoint(
    forum_id: UUID,
    db: Session = Depends(get_db)
):
    """Get a forum by ID"""
    forum = get_forum(db=db, forum_id=forum_id)
    if not forum:
        raise HTTPException(status_code=404, detail="Forum not found")
    return forum


@router.get("/forums/{forum_id}/topics", response_model=List[Dict[str, Any]])
def get_topics_by_forum_endpoint(
    forum_id: UUID,
    db: Session = Depends(get_db)
):
    """Get all topics for a specific forum with message counts (no authentication required)"""
    # Verify forum exists
    forum = get_forum(db=db, forum_id=forum_id)
    if not forum:
        raise HTTPException(status_code=404, detail="Forum not found")

    topics = get_topics_by_forum_with_message_count(db=db, forum_id=forum_id)
    return topics


@router.post("/topics", response_model=Topic, status_code=201)
def create_topic_with_message_endpoint(
    topic_data: TopicCreateWithMessage,
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db)
):
    """Create a new topic with its first message"""
    profile_id = profile.id  # the signed-in rider; an old app's `profile_id` is ignored
    # Verify forum exists
    forum = get_forum(db=db, forum_id=topic_data.forum_id)
    if not forum:
        raise HTTPException(status_code=404, detail="Forum not found")

    # Create topic
    topic_create = TopicCreate(
        title=topic_data.title,
        description=topic_data.description,
        forum_id=topic_data.forum_id
    )
    created_topic = create_topic(db=db, topic=topic_create)

    # Create first message
    message_create = MessageCreate(
        message=topic_data.first_message,
        topic_id=created_topic.id,
        profile_id=profile_id
    )
    create_message(db=db, message=message_create)

    return created_topic


@router.get("/topics/{topic_id}/messages", response_model=List[Dict[str, Any]])
def get_messages_by_topic_endpoint(
    topic_id: UUID,
    db: Session = Depends(get_db)
):
    """Get all messages for a specific topic with profile information (no authentication required)"""
    # Verify topic exists
    topic = get_topic(db=db, topic_id=topic_id)
    if not topic:
        raise HTTPException(status_code=404, detail="Topic not found")

    messages = get_messages_by_topic(db=db, topic_id=topic_id)

    # Format response with profile information
    result = []
    for message in messages:
        profile = message.profile
        message_dict = {
            'id': str(message.id),
            'message': message.message,
            'timestamp': message.timestamp.isoformat(),
            'topic_id': str(message.topic_id),
            'profile': {
                'id': str(profile.id),
                'user': profile.user,
                'full_name': profile.full_name,
                'image_url': profile.image_url,
            }
        }
        result.append(message_dict)

    return result


@router.post("/topics/{topic_id}/messages", response_model=Message, status_code=201)
def create_message_endpoint(
    topic_id: UUID,
    message_data: MessageCreateRequest,
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db)
):
    """Create a new message in a topic"""
    profile_id = profile.id  # the signed-in rider; an old app's `profile_id` is ignored
    # Verify topic exists
    topic = get_topic(db=db, topic_id=topic_id)
    if not topic:
        raise HTTPException(status_code=404, detail="Topic not found")

    # Create message
    message_create = MessageCreate(
        message=message_data.message,
        topic_id=topic_id,
        profile_id=profile_id
    )
    created_message = create_message(db=db, message=message_create)

    return created_message


@router.put("/topics/{topic_id}/messages/{message_id}", response_model=Message)
def update_message_endpoint(
    topic_id: UUID,
    message_id: UUID,
    message_data: MessageUpdateRequest,
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db)
):
    """Update a message in a topic (only by the message owner)"""
    profile_id = profile.id  # the signed-in rider; an old app's `profile_id` is ignored
    # Verify message exists
    message = get_message(db=db, message_id=message_id)
    if not message:
        raise HTTPException(status_code=404, detail="Message not found")

    # Verify message belongs to the topic
    if str(message.topic_id) != str(topic_id):
        raise HTTPException(status_code=400, detail="Message does not belong to this topic")

    # Verify message belongs to the profile
    if str(message.profile_id) != str(profile_id):
        raise HTTPException(status_code=403, detail="You can only edit your own messages")

    # Update message
    from app.schemas.message import MessageUpdate
    message_update = MessageUpdate(message=message_data.message)
    updated_message = update_message(db=db, message_id=message_id, message_update=message_update)
    if not updated_message:
        raise HTTPException(status_code=500, detail="Failed to update message")

    return updated_message


@router.delete("/topics/{topic_id}/messages/{message_id}", status_code=204)
def delete_message_endpoint(
    topic_id: UUID,
    message_id: UUID,
    profile: Profile = Depends(get_current_profile),
    db: Session = Depends(get_db)
):
    """Delete a message from a topic (only by the message owner)"""
    profile_id = profile.id  # the signed-in rider; an old app's `profile_id` is ignored
    # Verify message exists
    message = get_message(db=db, message_id=message_id)
    if not message:
        raise HTTPException(status_code=404, detail="Message not found")

    # Verify message belongs to the topic
    if str(message.topic_id) != str(topic_id):
        raise HTTPException(status_code=400, detail="Message does not belong to this topic")

    # Verify message belongs to the profile
    if str(message.profile_id) != str(profile_id):
        raise HTTPException(status_code=403, detail="You can only delete your own messages")

    # Delete message
    success = delete_message(db=db, message_id=message_id)
    if not success:
        raise HTTPException(status_code=500, detail="Failed to delete message")

    return None


@router.get("/topics/recent", response_model=List[Dict[str, Any]])
def get_recent_topics_endpoint(
    limit: int = 10,
    db: Session = Depends(get_db)
):
    """Get recent topics sorted by timestamp_opened with forum info and message counts (no authentication required)"""
    topics = get_recent_topics_with_forum_info(db=db, limit=limit)
    return topics

