#!/usr/bin/env python3
"""
One-off script to migrate profiles table to user table and add new fields.
Run this once on Railway: railway run python run_migration_once.py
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


def migrate():
    """Apply the migration to rename profiles to user and add new fields"""
    db = SessionLocal()
    try:
        # Check if profiles table exists
        if not table_exists('profiles'):
            if table_exists('user'):
                logger.info("✅ Table 'user' already exists. Migration already applied.")
                return
            else:
                logger.error("❌ Neither 'profiles' nor 'user' table exists.")
                sys.exit(1)
        
        logger.info("Starting migration: profiles -> user")
        
        # Step 1: Rename the table
        logger.info("Step 1: Renaming table 'profiles' to 'user'...")
        db.execute(text('ALTER TABLE profiles RENAME TO "user"'))
        db.commit()
        logger.info("✅ Table renamed")
        
        # Step 2: Add new columns
        logger.info("Step 2: Adding new columns...")
        inspector = inspect(engine)
        user_columns = [col['name'] for col in inspector.get_columns('user')]
        
        if 'days_ridden' not in user_columns:
            db.execute(text('ALTER TABLE "user" ADD COLUMN days_ridden INTEGER NOT NULL DEFAULT 0'))
            logger.info("✅ Added 'days_ridden'")
        
        if 'tiles_done' not in user_columns:
            db.execute(text('ALTER TABLE "user" ADD COLUMN tiles_done INTEGER NOT NULL DEFAULT 0'))
            logger.info("✅ Added 'tiles_done'")
        
        if 'location' not in user_columns:
            db.execute(text('ALTER TABLE "user" ADD COLUMN location VARCHAR(255)'))
            logger.info("✅ Added 'location'")
        
        db.commit()
        
        # Step 3: Update foreign keys in route_profile
        logger.info("Step 3: Updating foreign keys in 'route_profile'...")
        if table_exists('route_profile'):
            # Drop existing FK constraints on profile_id
            db.execute(text("""
                DO $$ 
                DECLARE 
                    r RECORD;
                BEGIN
                    FOR r IN (SELECT constraint_name FROM information_schema.table_constraints 
                              WHERE table_name = 'route_profile' 
                              AND constraint_type = 'FOREIGN KEY'
                              AND constraint_name LIKE '%profile_id%')
                    LOOP
                        EXECUTE 'ALTER TABLE route_profile DROP CONSTRAINT IF EXISTS ' || quote_ident(r.constraint_name);
                    END LOOP;
                END $$;
            """))
            # Add new FK constraint
            db.execute(text('ALTER TABLE route_profile ADD CONSTRAINT route_profile_profile_id_fkey FOREIGN KEY (profile_id) REFERENCES "user"(id)'))
            db.commit()
            logger.info("✅ Updated foreign keys in 'route_profile'")
        
        # Step 4: Update foreign keys in guide_profile
        logger.info("Step 4: Updating foreign keys in 'guide_profile'...")
        if table_exists('guide_profile'):
            # Drop existing FK constraints on profile_id
            db.execute(text("""
                DO $$ 
                DECLARE 
                    r RECORD;
                BEGIN
                    FOR r IN (SELECT constraint_name FROM information_schema.table_constraints 
                              WHERE table_name = 'guide_profile' 
                              AND constraint_type = 'FOREIGN KEY'
                              AND constraint_name LIKE '%profile_id%')
                    LOOP
                        EXECUTE 'ALTER TABLE guide_profile DROP CONSTRAINT IF EXISTS ' || quote_ident(r.constraint_name);
                    END LOOP;
                END $$;
            """))
            # Add new FK constraint
            db.execute(text('ALTER TABLE guide_profile ADD CONSTRAINT guide_profile_profile_id_fkey FOREIGN KEY (profile_id) REFERENCES "user"(id)'))
            db.commit()
            logger.info("✅ Updated foreign keys in 'guide_profile'")
        
        logger.info("✅ Migration completed successfully!")
        print("\n✅ Migration completed!")
        print("   - Table 'profiles' renamed to 'user'")
        print("   - Added columns: days_ridden, tiles_done, location")
        print("   - Updated foreign key constraints")
        
    except Exception as e:
        logger.error(f"❌ Error: {e}", exc_info=True)
        db.rollback()
        print(f"\n❌ Error: {e}")
        sys.exit(1)
    finally:
        db.close()


if __name__ == "__main__":
    migrate()

