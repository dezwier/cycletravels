#!/usr/bin/env python3
"""
Script to migrate the profiles table to user table and add new fields.
This script applies the database migration directly using SQL.
"""

import sys
from sqlalchemy import text, inspect
from app.db.session import engine, SessionLocal
import logging

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)


def table_exists(table_name: str) -> bool:
    """Check if a table exists in the database"""
    inspector = inspect(engine)
    return table_name in inspector.get_table_names()


def get_foreign_key_constraints(table_name: str, column_name: str):
    """Get foreign key constraint names for a specific column"""
    inspector = inspect(engine)
    fks = inspector.get_foreign_keys(table_name)
    return [fk['name'] for fk in fks if column_name in fk.get('constrained_columns', [])]


def migrate():
    """Apply the migration to rename profiles to user and add new fields"""
    db = SessionLocal()
    try:
        # Check if profiles table exists
        if not table_exists('profiles'):
            if table_exists('user'):
                logger.info("✅ Table 'user' already exists. Migration may have already been applied.")
                return
            else:
                logger.error("❌ Neither 'profiles' nor 'user' table exists. Cannot migrate.")
                sys.exit(1)
        
        logger.info("Starting migration: profiles -> user")
        
        # Step 1: Rename the table from 'profiles' to 'user'
        logger.info("Step 1: Renaming table 'profiles' to 'user'...")
        db.execute(text("ALTER TABLE profiles RENAME TO \"user\""))
        db.commit()
        logger.info("✅ Table renamed successfully")
        
        # Step 2: Add new columns
        logger.info("Step 2: Adding new columns...")
        
        # Check if columns already exist before adding
        inspector = inspect(engine)
        user_columns = [col['name'] for col in inspector.get_columns('user')]
        
        if 'days_ridden' not in user_columns:
            db.execute(text("ALTER TABLE \"user\" ADD COLUMN days_ridden INTEGER NOT NULL DEFAULT 0"))
            logger.info("✅ Added column 'days_ridden'")
        else:
            logger.info("⚠️  Column 'days_ridden' already exists")
        
        if 'tiles_done' not in user_columns:
            db.execute(text("ALTER TABLE \"user\" ADD COLUMN tiles_done INTEGER NOT NULL DEFAULT 0"))
            logger.info("✅ Added column 'tiles_done'")
        else:
            logger.info("⚠️  Column 'tiles_done' already exists")
        
        if 'location' not in user_columns:
            db.execute(text("ALTER TABLE \"user\" ADD COLUMN location VARCHAR(255)"))
            logger.info("✅ Added column 'location'")
        else:
            logger.info("⚠️  Column 'location' already exists")
        
        db.commit()
        
        # Step 3: Update foreign key constraints in route_profile
        logger.info("Step 3: Updating foreign key constraints in 'route_profile'...")
        if table_exists('route_profile'):
            fk_names = get_foreign_key_constraints('route_profile', 'profile_id')
            for fk_name in fk_names:
                db.execute(text(f"ALTER TABLE route_profile DROP CONSTRAINT IF EXISTS {fk_name}"))
            db.execute(text(
                "ALTER TABLE route_profile "
                "ADD CONSTRAINT route_profile_profile_id_fkey "
                "FOREIGN KEY (profile_id) REFERENCES \"user\"(id)"
            ))
            db.commit()
            logger.info("✅ Updated foreign keys in 'route_profile'")
        else:
            logger.info("⚠️  Table 'route_profile' does not exist, skipping")
        
        # Step 4: Update foreign key constraints in guide_profile
        logger.info("Step 4: Updating foreign key constraints in 'guide_profile'...")
        if table_exists('guide_profile'):
            fk_names = get_foreign_key_constraints('guide_profile', 'profile_id')
            for fk_name in fk_names:
                db.execute(text(f"ALTER TABLE guide_profile DROP CONSTRAINT IF EXISTS {fk_name}"))
            db.execute(text(
                "ALTER TABLE guide_profile "
                "ADD CONSTRAINT guide_profile_profile_id_fkey "
                "FOREIGN KEY (profile_id) REFERENCES \"user\"(id)"
            ))
            db.commit()
            logger.info("✅ Updated foreign keys in 'guide_profile'")
        else:
            logger.info("⚠️  Table 'guide_profile' does not exist, skipping")
        
        logger.info("✅ Migration completed successfully!")
        print("\n✅ Migration completed successfully!")
        print("   - Table 'profiles' renamed to 'user'")
        print("   - Added columns: days_ridden, tiles_done, location")
        print("   - Updated foreign key constraints")
        
    except Exception as e:
        logger.error(f"❌ Error during migration: {e}", exc_info=True)
        db.rollback()
        print(f"\n❌ Error: {e}")
        sys.exit(1)
    finally:
        db.close()


if __name__ == "__main__":
    migrate()

