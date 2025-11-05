#!/usr/bin/env python3
"""
Simple script to drop all tables except guides and rebuild with new schema.
Run on Railway: railway run python reset_db_except_guides.py
"""

import sys
from sqlalchemy import text, inspect
from app.db.session import engine, SessionLocal, Base
from app.db.base import *  # Import all models
import logging

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)


def reset_and_rebuild():
    """Drop all tables except guides, then rebuild with new schema"""
    db = SessionLocal()
    try:
        inspector = inspect(engine)
        all_tables = inspector.get_table_names()
        
        logger.info(f"Found tables: {all_tables}")
        
        # Drop all tables except guides
        tables_to_drop = [t for t in all_tables if t != 'guides']
        
        if tables_to_drop:
            logger.info(f"Dropping tables: {tables_to_drop}")
            # Drop with CASCADE to handle foreign keys
            for table in tables_to_drop:
                db.execute(text(f'DROP TABLE IF EXISTS "{table}" CASCADE'))
            db.commit()
            logger.info("✅ Dropped all tables except guides")
        else:
            logger.info("No tables to drop")
        
        # Recreate all tables with new schema
        logger.info("Creating all tables with new schema...")
        Base.metadata.create_all(bind=engine)
        logger.info("✅ Created all tables")
        
        print("\n✅ Database reset complete!")
        print("   - Dropped all tables except guides")
        print("   - Recreated tables with new schema:")
        print("     * 'user' table (renamed from profiles)")
        print("     * Added: days_ridden, tiles_done, location")
        
    except Exception as e:
        logger.error(f"❌ Error: {e}", exc_info=True)
        db.rollback()
        print(f"\n❌ Error: {e}")
        sys.exit(1)
    finally:
        db.close()


if __name__ == "__main__":
    reset_and_rebuild()

