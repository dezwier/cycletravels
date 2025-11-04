#!/bin/bash
# Backend startup script for Cycle Travels

echo "Starting Cycle Travels Backend..."
echo "================================"
echo ""

# Check if Python is available
if ! command -v python &> /dev/null; then
    echo "Error: Python is not installed or not in PATH"
    exit 1
fi

# Check if uvicorn is installed
if ! python -m uvicorn --help &> /dev/null; then
    echo "Installing dependencies..."
    pip install -r requirements.txt
fi

# Check database connection
echo "Checking database connection..."
python -c "from app.db.session import engine; conn = engine.connect(); print('✓ Database connection successful'); conn.close()" 2>/dev/null
if [ $? -ne 0 ]; then
    echo "⚠ Warning: Database connection failed. Make sure PostgreSQL is running and the database is set up."
    echo "See README.md for database setup instructions."
    echo ""
fi

echo ""
echo "Starting server on http://localhost:8000"
echo "API docs available at http://localhost:8000/docs"
echo "Press Ctrl+C to stop"
echo ""

# Start the server
python -m uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
