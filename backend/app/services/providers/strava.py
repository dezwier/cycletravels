from __future__ import annotations

from datetime import datetime, timezone
from typing import Optional
from urllib.parse import urlencode

import httpx

from app.core.config import settings
from app.services.gpx_parse import gpx_from_streams
from app.services.providers.base import (
    ActivityPage,
    ListedActivity,
    OAuthTokens,
    ProbeResult,
    ProviderAuthError,
    ProviderNotConfigured,
    TrackPayload,
)
from app.services.providers.strava_rate_limit import rate_limit_error

STRAVA_AUTHORIZE = "https://www.strava.com/oauth/authorize"
STRAVA_TOKEN = "https://www.strava.com/oauth/token"
STRAVA_API = "https://www.strava.com/api/v3"

CYCLING_SPORTS = {
    "Ride",
    "EBikeRide",
    "EMountainBikeRide",
    "GravelRide",
    "MountainBikeRide",
    "VirtualRide",
    "Handcycle",
    "Velomobile",
}


def _utcnow() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


class StravaProvider:
    slug = "strava"

    @property
    def is_configured(self) -> bool:
        return bool(settings.STRAVA_CLIENT_ID and settings.STRAVA_CLIENT_SECRET)

    def _require_configured(self) -> None:
        if not self.is_configured:
            raise ProviderNotConfigured("Strava is not configured")

    def authorize_url(self, state: str, redirect_uri: str) -> str:
        self._require_configured()
        query = urlencode(
            {
                "client_id": settings.STRAVA_CLIENT_ID,
                "redirect_uri": redirect_uri,
                "response_type": "code",
                "approval_prompt": "auto",
                "scope": "read,activity:read_all",
                "state": state,
            }
        )
        return f"{STRAVA_AUTHORIZE}?{query}"

    def exchange_code(self, code: str, redirect_uri: str) -> OAuthTokens:
        self._require_configured()
        response = self._post(
            STRAVA_TOKEN,
            {
                "client_id": settings.STRAVA_CLIENT_ID,
                "client_secret": settings.STRAVA_CLIENT_SECRET,
                "code": code,
                "grant_type": "authorization_code",
            },
        )
        if response.status_code >= 400:
            raise ProviderAuthError(f"Strava token exchange failed: {response.text}")
        return self._tokens_from_payload(response.json())

    def refresh(self, refresh_token: str) -> OAuthTokens:
        self._require_configured()
        response = self._post(
            STRAVA_TOKEN,
            {
                "client_id": settings.STRAVA_CLIENT_ID,
                "client_secret": settings.STRAVA_CLIENT_SECRET,
                "refresh_token": refresh_token,
                "grant_type": "refresh_token",
            },
        )
        if response.status_code >= 400:
            raise ProviderAuthError(f"Strava token refresh failed: {response.text}")
        return self._tokens_from_payload(response.json())

    def list_activities(self, access_token: str, cursor: Optional[dict]) -> ActivityPage:
        # Strava's page=N pagination silently stops after a few pages, which made
        # sync look finished after skipping already-imported rides. Walk history
        # with `before` until a page comes back empty. Incremental jobs pass `after`.
        per_page = 200
        if cursor and cursor.get("per_page"):
            per_page = int(cursor["per_page"])
        params: dict = {"per_page": per_page}
        if cursor and cursor.get("after") is not None:
            params["after"] = int(cursor["after"])
        if cursor and cursor.get("before"):
            params["before"] = int(cursor["before"])
        response = self._get(
            access_token,
            f"{STRAVA_API}/athlete/activities",
            params=params,
        )
        rows = response.json()
        if not isinstance(rows, list):
            rows = []
        activities = [self._listed(row) for row in rows]
        if not activities:
            return ActivityPage(activities=[], next_cursor=None, done=True)
        oldest = _oldest_epoch(activities)
        if oldest is None:
            return ActivityPage(activities=activities, next_cursor=None, done=True)
        next_before = oldest
        prev_before = int(cursor["before"]) if cursor and cursor.get("before") else None
        if prev_before is not None and next_before >= prev_before:
            next_before = prev_before - 1
        next_cursor: dict = {"before": next_before}
        if cursor and cursor.get("after") is not None:
            next_cursor["after"] = int(cursor["after"])
        return ActivityPage(
            activities=activities,
            next_cursor=next_cursor,
            done=False,
        )

    def probe_changes(self, access_token: str, watermark: Optional[dict]) -> ProbeResult:
        page = self.list_activities(access_token, {"per_page": 1})
        newest = next((row for row in page.activities if row.is_cycling), None)
        if newest is None:
            newest = page.activities[0] if page.activities else None
        if newest is None:
            return ProbeResult(needs_sync=False)
        known = (watermark or {}).get("newest_external_id")
        return ProbeResult(
            needs_sync=str(newest.external_id) != str(known or ""),
            newest_external_id=newest.external_id,
            newest_started_at=newest.started_at,
            sample_ids=[newest.external_id],
        )

    def athlete(self, access_token: str) -> dict:
        """The connected athlete; ProviderAuthError once the rider revoked access."""
        return self._get(access_token, f"{STRAVA_API}/athlete").json()

    def get_activity(self, access_token: str, external_id: str) -> ListedActivity:
        response = self._get(access_token, f"{STRAVA_API}/activities/{external_id}")
        payload = response.json()
        if not isinstance(payload, dict) or payload.get("id") is None:
            raise ValueError(f"Strava activity {external_id} not found")
        return self._listed(payload)

    def fetch_track(self, access_token: str, listed: ListedActivity) -> TrackPayload:
        response = self._get(
            access_token,
            f"{STRAVA_API}/activities/{listed.external_id}/streams",
            params={"keys": "latlng,altitude,time,heartrate,watts,velocity_smooth", "key_by_type": "true"},
        )
        payload = response.json()
        latlng = _stream_data(payload, "latlng") or []
        altitude = _stream_data(payload, "altitude")
        times = _stream_data(payload, "time")
        heartrate = _stream_data(payload, "heartrate")
        watts = _stream_data(payload, "watts")
        velocity = _stream_data(payload, "velocity_smooth")
        if not latlng:
            raise ValueError("Activity has no GPS stream")
        gpx_bytes = gpx_from_streams(
            name=listed.name,
            latlng=latlng,
            altitude=altitude,
            times=times,
            started_at=listed.started_at,
            heartrate=heartrate,
            watts=watts,
            velocity=velocity,
        )
        return TrackPayload(
            gpx_bytes=gpx_bytes,
            name=listed.name,
            sport_type=listed.sport_type,
            started_at=listed.started_at,
            duration_s=listed.duration_s,
            elapsed_s=listed.elapsed_s,
            distance_m=listed.distance_m,
            elevation_m=listed.elevation_m,
        )

    def _get(self, access_token: str, url: str, params: Optional[dict] = None) -> httpx.Response:
        with httpx.Client(timeout=45) as client:
            response = client.get(
                url,
                params=params,
                headers={"Authorization": f"Bearer {access_token}"},
            )
        self._raise_for_rate_limit(response)
        if response.status_code == 401:
            raise ProviderAuthError("Strava access token rejected")
        if response.status_code == 404:
            raise ValueError("Activity has no GPS stream")
        if response.status_code >= 400:
            raise RuntimeError(f"Strava request failed ({response.status_code}): {response.text}")
        return response

    def _post(self, url: str, data: dict) -> httpx.Response:
        with httpx.Client(timeout=30) as client:
            response = client.post(url, data=data)
        self._raise_for_rate_limit(response)
        return response

    def _raise_for_rate_limit(self, response: httpx.Response) -> None:
        error = rate_limit_error(
            status_code=response.status_code,
            headers=dict(response.headers),
            body=response.text,
        )
        if error is not None:
            raise error

    def _tokens_from_payload(self, data: dict) -> OAuthTokens:
        athlete = data.get("athlete") or {}
        expires_at = None
        if data.get("expires_at"):
            expires_at = datetime.fromtimestamp(int(data["expires_at"]), tz=timezone.utc).replace(
                tzinfo=None
            )
        first = athlete.get("firstname") or ""
        last = athlete.get("lastname") or ""
        display = " ".join(part for part in (first, last) if part) or athlete.get("username")
        return OAuthTokens(
            access_token=data["access_token"],
            refresh_token=data.get("refresh_token"),
            expires_at=expires_at,
            scopes=data.get("scope") or "read,activity:read_all",
            external_user_id=str(athlete.get("id")) if athlete.get("id") is not None else None,
            display_name=display,
        )

    def _listed(self, row: dict) -> ListedActivity:
        sport = row.get("sport_type") or row.get("type") or ""
        started = None
        if row.get("start_date"):
            started = datetime.fromisoformat(row["start_date"].replace("Z", "+00:00")).replace(
                tzinfo=None
            )
        return ListedActivity(
            external_id=str(row["id"]),
            name=row.get("name") or "Ride",
            sport_type=sport,
            started_at=started,
            duration_s=row.get("moving_time") or row.get("elapsed_time"),
            elapsed_s=row.get("elapsed_time"),
            distance_m=float(row["distance"]) if row.get("distance") is not None else None,
            elevation_m=float(row["total_elevation_gain"])
            if row.get("total_elevation_gain") is not None
            else None,
            is_cycling=sport in CYCLING_SPORTS,
        )


def _oldest_epoch(activities: list[ListedActivity]) -> Optional[int]:
    oldest: Optional[int] = None
    for listed in activities:
        if listed.started_at is None:
            continue
        started = listed.started_at
        if started.tzinfo is None:
            started = started.replace(tzinfo=timezone.utc)
        ts = int(started.timestamp())
        if oldest is None or ts < oldest:
            oldest = ts
    return oldest


def _stream_data(payload, key: str):
    if isinstance(payload, dict):
        item = payload.get(key)
        if isinstance(item, dict):
            return item.get("data")
        return None
    if isinstance(payload, list):
        for item in payload:
            if item.get("type") == key:
                return item.get("data")
    return None
