#!/usr/bin/env python3
"""
Script to insert default forum records into the database.
"""

import sys
from datetime import date
from app.db.session import SessionLocal
from app.models.forum import Forum
import logging

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)


def insert_forums():
    """Insert default forum records"""
    db = SessionLocal()
    try:
        # Check if forums already exist
        existing_count = db.query(Forum).count()
        if existing_count > 0:
            logger.info(f"Found {existing_count} existing forum(s). Skipping insertion.")
            print(f"\n⚠️  Forums already exist in the database. Skipping insertion.")
            return
        
        # Define forums to insert
        forums_data = [
            {
                "title": "Routes",
                "description": "Share and discover cycling routes from around the world. Post your favorite routes, ask for recommendations, and discuss route planning.",
                "date_opened": date.today()
            },
            {
                "title": "Travels",
                "description": "Share your cycling travel experiences, adventures, and stories. Connect with fellow cyclists who have explored similar destinations.",
                "date_opened": date.today()
            },
            {
                "title": "Gear",
                "description": "Discuss cycling gear, equipment reviews, recommendations, and maintenance tips. Share your experiences with bikes, accessories, and tools.",
                "date_opened": date.today()
            },
            {
                "title": "Connect",
                "description": "Connect with other cyclists, find riding partners, organize group rides, and build your cycling community.",
                "date_opened": date.today()
            },
            {
                "title": "Other",
                "description": "General discussions about cycling, training tips, nutrition, safety, and any other cycling-related topics that don't fit in the other forums.",
                "date_opened": date.today()
            }
        ]
        
        # Create and insert forums
        forums = []
        for forum_data in forums_data:
            forum = Forum(**forum_data)
            forums.append(forum)
            db.add(forum)
        
        db.commit()
        
        # Refresh to get IDs
        for forum in forums:
            db.refresh(forum)
        
        logger.info(f"✅ Successfully inserted {len(forums)} forum(s) into the database.")
        print(f"\n✅ Successfully inserted {len(forums)} forum(s):")
        for forum in forums:
            print(f"  - {forum.title} (ID: {forum.id})")
        
    except Exception as e:
        logger.error(f"Error inserting forums: {e}", exc_info=True)
        db.rollback()
        print(f"\n❌ Error: {e}")
        sys.exit(1)
    finally:
        db.close()


if __name__ == "__main__":
    insert_forums()



