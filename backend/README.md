# Cycle Travels Backend

FastAPI backend for the Cycle Travels application, deployed on Railway.

## Prerequisites

1. **Python 3.11+**
2. **Railway account** (for deployment)

## Railway Deployment

The backend is configured to run on Railway and automatically connects to Railway's PostgreSQL database.

### Setup on Railway

1. **Create a new Railway project**
2. **Add PostgreSQL service** - Railway will automatically create a database
3. **Add GitHub service** - Connect your repository
   - Set **Root Directory** to `backend`
   - Railway will automatically detect the `Procfile` and deploy
4. **Connect services** - Railway automatically provides `DATABASE_URL` to your backend service

### Configuration

Railway automatically provides:
- `DATABASE_URL` - PostgreSQL connection string
- `PORT` - Port for the web service

The app will automatically:
- Bring the schema up to date before each deploy (`alembic upgrade head`, the api's pre-deploy command in `.railway/railway.ts`)
- Connect to Railway's PostgreSQL database
- Start on the correct port

## API Documentation

Once deployed, access:
- **Swagger UI**: `https://your-app.railway.app/docs`
- **ReDoc**: `https://your-app.railway.app/redoc`
- **OpenAPI JSON**: `https://your-app.railway.app/openapi.json`

## API Endpoints

### Profiles
- `POST /api/v1/profiles` - Create a new profile (sign up)
- `POST /api/v1/profiles/login` - Login (sign in)
- `GET /api/v1/profiles/{profile_id}` - Get profile by ID

### Routes
- Additional endpoints available under `/api/v1/routes`

### Guides
- Additional endpoints available under `/api/v1/guides`

## Troubleshooting

### Deployment Issues

1. **Check Railway logs** - Go to your service → Deployments → View logs
2. **Verify database connection** - Make sure `DATABASE_URL` is set in Variables
3. **Check root directory** - Should be set to `backend` in service settings

### Database Connection Errors

- Verify PostgreSQL service is running in Railway
- Check that `DATABASE_URL` is automatically provided (Railway does this when services are connected)
- Review deployment logs for connection errors

## Development

For local development, set the `SQLALCHEMY_DATABASE_URI` environment variable to point to your development database.
