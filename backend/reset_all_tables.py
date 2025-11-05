#!/usr/bin/env python3
"""
Script to drop all tables and rebuild with new schema.

To run locally and connect to Railway database:
  1. Get your Railway database PUBLIC URL (not the internal one):
     - Go to Railway dashboard → Your PostgreSQL service → Variables
     - Look for DATABASE_URL or PGPUBLICURL
     - OR use Railway CLI: railway variables
  
  2. Set the DATABASE_URL environment variable:
     export DATABASE_URL="postgresql://user:password@hostname.up.railway.app:port/dbname"
  
  3. Run the script:
     cd backend
     python reset_all_tables.py

Or run directly on Railway:
  cd backend
  railway run python reset_all_tables.py
"""

import sys
import os
from sqlalchemy import text, inspect
from app.db.session import engine, SessionLocal, Base
from app.db.base import *  # Import all models
from app.core.config import settings
import logging

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)


def reset_all_tables():
    """Drop all tables, then rebuild with new schema"""
    try:
        db_uri = settings.database_uri
        # Check if we're trying to use Railway's internal hostname from local machine
        if "railway.internal" in db_uri:
            logger.error("❌ Cannot connect to Railway's internal database from local machine.")
            logger.error("")
            logger.error("To connect to Railway database from your local machine:")
            logger.error("  1. Get your PUBLIC database URL from Railway dashboard:")
            logger.error("     - Go to PostgreSQL service → Variables → Look for PGPUBLICURL or DATABASE_URL")
            logger.error("     - Or use: railway variables")
            logger.error("  2. Set the PUBLIC URL (not internal) as environment variable:")
            logger.error('     export DATABASE_URL="postgresql://user:pass@*.up.railway.app:port/db"')
            logger.error("  3. Make sure the URL uses '*.up.railway.app' (public), not 'railway.internal'")
            logger.error("")
            logger.error("Or run directly on Railway:")
            logger.error("  cd backend")
            logger.error("  railway run python reset_all_tables.py")
            sys.exit(1)
    except ValueError as e:
        logger.error(f"❌ Database configuration error: {e}")
        logger.error("")
        logger.error("Set DATABASE_URL environment variable to connect to Railway database:")
        logger.error('  export DATABASE_URL="postgresql://user:pass@host:port/db"')
        sys.exit(1)
    
    db = SessionLocal()
    try:
        inspector = inspect(engine)
        all_tables = inspector.get_table_names()
        
        logger.info(f"Found tables: {all_tables}")
        
        if all_tables:
            logger.warning(f"Dropping ALL tables: {all_tables}")
            # Drop all tables with CASCADE to handle foreign keys
            for table in all_tables:
                db.execute(text(f'DROP TABLE IF EXISTS "{table}" CASCADE'))
            db.commit()
            logger.info("✅ Dropped all tables")
        else:
            logger.info("No tables to drop")
        
        # Recreate all tables with new schema
        logger.info("Creating all tables with new schema...")
        Base.metadata.create_all(bind=engine)
        logger.info("✅ Created all tables")
        
        # Verify tables were created
        inspector = inspect(engine)
        new_tables = inspector.get_table_names()
        logger.info(f"Created tables: {new_tables}")
        
        print("\n✅ Database reset complete!")
        print("   - Dropped all tables")
        print("   - Recreated tables with new schema:")
        for table in new_tables:
            print(f"     * {table}")
        
    except Exception as e:
        logger.error(f"❌ Error: {e}", exc_info=True)
        db.rollback()
        print(f"\n❌ Error: {e}")
        sys.exit(1)
    finally:
        db.close()


if __name__ == "__main__":
    reset_all_tables()

