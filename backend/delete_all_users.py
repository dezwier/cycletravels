#!/usr/bin/env python3
"""
Script to delete all users (profiles) from the database.
This will also delete related data (routes, guides) due to cascade relationships.

WARNING: This is a destructive operation. Use with caution!
"""

import sys
from app.db.session import SessionLocal
from app.models.profile import Profile
import logging

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)


def delete_all_users():
    """Delete all profiles from the database"""
    db = SessionLocal()
    try:
        # Get count before deletion
        count = db.query(Profile).count()
        logger.info(f"Found {count} profiles to delete")
        
        if count == 0:
            logger.info("No profiles to delete. Database is already empty.")
            return
        
        # Confirm deletion
        print(f"\n⚠️  WARNING: This will delete {count} profile(s) from the database!")
        print("This includes all related routes and guides associated with these profiles.")
        response = input("Type 'DELETE' to confirm: ")
        
        if response != "DELETE":
            print("Operation cancelled.")
            return
        
        # Delete all profiles
        # Due to cascade relationships, this will also delete:
        # - RouteProfile entries
        # - GuideProfile entries
        # - Routes and Guides that are only associated with these profiles
        deleted = db.query(Profile).delete()
        db.commit()
        
        logger.info(f"✅ Successfully deleted {deleted} profile(s) from the database.")
        print(f"\n✅ Successfully deleted {deleted} profile(s)!")
        
    except Exception as e:
        logger.error(f"Error deleting profiles: {e}", exc_info=True)
        db.rollback()
        print(f"\n❌ Error: {e}")
        sys.exit(1)
    finally:
        db.close()


if __name__ == "__main__":
    delete_all_users()

