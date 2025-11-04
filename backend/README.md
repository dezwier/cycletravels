# Cycle Travels Backend

FastAPI backend for the Cycle Travels application.

## Prerequisites

1. **Python 3.9+**
2. **PostgreSQL** (version 12+)
3. **pip** (Python package manager)

## Setup

### 1. Install Dependencies

```bash
cd backend
pip install -r requirements.txt
```

### 2. Database Setup

The backend uses PostgreSQL. Make sure PostgreSQL is running on your system.

**Create database and user:**

```bash
# Create the database user (if it doesn't exist)
psql -d postgres -c "CREATE USER \"user\" WITH PASSWORD 'password';"

# Grant superuser privileges (for development)
psql -d postgres -c "ALTER USER \"user\" WITH SUPERUSER;"

# Create the database
psql -d postgres -c "CREATE DATABASE cycletravels OWNER \"user\";"
```

**Create tables:**

```bash
cd backend
python -c "from app.db.base import Base; from app.models import profile, route, route_profile; from app.db.session import engine; Base.metadata.create_all(bind=engine); print('Tables created successfully!')"
```

### 3. Configuration

The backend uses default configuration from `app/core/config.py`. For production, create a `.env` file:

```bash
# backend/.env
SQLALCHEMY_DATABASE_URI=postgresql://user:password@localhost/cycletravels
SECRET_KEY=your-secret-key-here-change-in-production
```

## Running the Backend

### Development Mode (with auto-reload)

```bash
cd backend
python -m uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

The server will start on `http://localhost:8000`

### Alternative: Direct Python

```bash
cd backend
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

## API Documentation

Once the server is running, you can access:

- **Swagger UI**: http://localhost:8000/docs
- **ReDoc**: http://localhost:8000/redoc
- **OpenAPI JSON**: http://localhost:8000/openapi.json

## API Endpoints

### Profiles
- `POST /api/v1/profiles` - Create a new profile (sign up)
- `POST /api/v1/profiles/login` - Login (sign in)
- `GET /api/v1/profiles/{profile_id}` - Get profile by ID

### Routes
- Additional endpoints available under `/api/v1/routes`

## Troubleshooting

### Connection Refused Errors

1. **Check PostgreSQL is running:**
   ```bash
   pg_isready
   ```

2. **Verify database exists:**
   ```bash
   psql -lqt | cut -d \| -f 1 | grep -qw cycletravels && echo "Database exists" || echo "Database does not exist"
   ```

3. **Test database connection:**
   ```bash
   cd backend
   python -c "from app.db.session import engine; conn = engine.connect(); print('Database connection successful!'); conn.close()"
   ```

### Port Already in Use

If port 8000 is already in use, you can:
- Use a different port: `--port 8001`
- Find and kill the process using port 8000:
  ```bash
  lsof -ti:8000 | xargs kill
  ```

## Development Tips

- The `--reload` flag enables auto-reload on code changes
- Use `--host 0.0.0.0` to allow connections from other devices on your network
- Check the terminal output for detailed error messages
- Use the Swagger UI at `/docs` to test API endpoints interactively

