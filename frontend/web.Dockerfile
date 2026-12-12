# The web app (lib/main_web.dart) on Railway's `web` service: Flutter builds it, Caddy serves it.
# Railway service settings: root /frontend, this Dockerfile, PORT 8080. Build args come from the service's variables: API_BASE_URL (the environment's API),
# MAPBOX_ACCESS_TOKEN, and FIREBASE_WEB_API_KEY / FIREBASE_WEB_APP_ID (sign-in; without them only
# the example map).
FROM ghcr.io/cirruslabs/flutter:3.38.5 AS build
WORKDIR /app
COPY pubspec.yaml pubspec.lock ./
RUN flutter pub get
COPY . .
ARG API_BASE_URL
ARG MAPBOX_ACCESS_TOKEN
ARG FIREBASE_WEB_API_KEY=""
ARG FIREBASE_WEB_APP_ID=""
RUN flutter build web --release -t lib/main_web.dart \
      --dart-define=API_BASE_URL=$API_BASE_URL \
      --dart-define=MAPBOX_ACCESS_TOKEN=$MAPBOX_ACCESS_TOKEN \
      --dart-define=FIREBASE_WEB_API_KEY=$FIREBASE_WEB_API_KEY \
      --dart-define=FIREBASE_WEB_APP_ID=$FIREBASE_WEB_APP_ID

FROM caddy:2-alpine
COPY --from=build /app/build/web /srv
CMD ["sh", "-c", "caddy file-server --root /srv --listen :${PORT:-8080}"]
