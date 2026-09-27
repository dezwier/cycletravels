from __future__ import annotations

from datetime import datetime, timezone
from typing import Optional
from urllib.parse import urlencode

import httpx

from app.core.config import settings
from app.services.gpx_parse import wall_clock_seconds
from app.services.providers.base import (
    ActivityPage,
    ListedActivity,
    OAuthTokens,
    ProbeResult,
    ProviderAuthError,
    ProviderNotConfigured,
    TrackPayload,
)

KOMOOT_AUTHORIZE = "https://auth-api.main.komoot.net/oauth/authorize"
KOMOOT_TOKEN = "https://auth-api.main.komoot.net/oauth/token"
KOMOOT_API = "https://external-api.komoot.de/v007"

CYCLING_SPORTS = {
    "touringbicycle",
    "mtb",
    "mtb_easy",
    "mtb_advanced",
    "racebike",
    "e-touringbicycle",
    "e-mtb",
    "e-mtb_easy",
    "e-mtb_advanced",
    "e-racebike",
    "unicycle",
}


def _komoot_elapsed(row: dict) -> Optional[int]:
    return wall_clock_seconds(row.get("duration"), row.get("time_in_motion"))


class KomootProvider:
    slug = "komoot"

    @property
    def is_configured(self) -> bool:
        return bool(settings.KOMOOT_CLIENT_ID and settings.KOMOOT_CLIENT_SECRET)

    def _require_configured(self) -> None:
        if not self.is_configured:
            raise ProviderNotConfigured("Komoot API access is not configured")

    def authorize_url(self, state: str, redirect_uri: str) -> str:
        self._require_configured()
        query = urlencode(
            {
                "client_id": settings.KOMOOT_CLIENT_ID,
                "redirect_uri": redirect_uri,
                "response_type": "code",
                "scope": "profile_w",
                "state": state,
            }
        )
        return f"{KOMOOT_AUTHORIZE}?{query}"

    def exchange_code(self, code: str, redirect_uri: str) -> OAuthTokens:
        self._require_configured()
        with httpx.Client(timeout=30) as client:
            response = client.post(
                KOMOOT_TOKEN,
                data={
                    "client_id": settings.KOMOOT_CLIENT_ID,
                    "client_secret": settings.KOMOOT_CLIENT_SECRET,
                    "code": code,
                    "grant_type": "authorization_code",
                    "redirect_uri": redirect_uri,
                },
            )
        if response.status_code >= 400:
            raise ProviderAuthError(f"Komoot token exchange failed: {response.text}")
        return self._tokens_from_payload(response.json())

    def refresh(self, refresh_token: str) -> OAuthTokens:
        self._require_configured()
        with httpx.Client(timeout=30) as client:
            response = client.post(
                KOMOOT_TOKEN,
                data={
                    "client_id": settings.KOMOOT_CLIENT_ID,
                    "client_secret": settings.KOMOOT_CLIENT_SECRET,
                    "refresh_token": refresh_token,
                    "grant_type": "refresh_token",
                },
            )
        if response.status_code >= 400:
            raise ProviderAuthError(f"Komoot token refresh failed: {response.text}")
        return self._tokens_from_payload(response.json())

    def list_activities(self, access_token: str, cursor: Optional[dict]) -> ActivityPage:
        user_id = (cursor or {}).get("user_id")
        if not user_id:
            user_id = self._current_user_id(access_token)
        page_url = (cursor or {}).get("next")
        if not page_url:
            page_url = f"{KOMOOT_API}/users/{user_id}/tours/"
        limit = int((cursor or {}).get("limit") or 50)
        with httpx.Client(timeout=45) as client:
            response = client.get(
                page_url,
                params=None
                if (cursor or {}).get("next")
                else {"type": "tour_recorded", "limit": limit},
                headers={"Authorization": f"Bearer {access_token}"},
            )
        if response.status_code == 401:
            raise ProviderAuthError("Komoot access token rejected")
        if response.status_code >= 400:
            raise RuntimeError(f"Komoot list failed ({response.status_code}): {response.text}")
        payload = response.json()
        embedded = payload.get("_embedded") or {}
        tours = embedded.get("tours") or []
        activities = [self._listed(row) for row in tours]
        next_link = ((payload.get("_links") or {}).get("next") or {}).get("href")
        done = not next_link
        next_cursor = None if done else {"user_id": user_id, "next": next_link}
        return ActivityPage(activities=activities, next_cursor=next_cursor, done=done)

    def probe_changes(self, access_token: str, watermark: Optional[dict]) -> ProbeResult:
        page = self.list_activities(access_token, {"limit": 5})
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
            sample_ids=[row.external_id for row in page.activities[:5]],
        )

    def get_activity(self, access_token: str, external_id: str) -> ListedActivity:
        url = f"{KOMOOT_API}/tours/{external_id}"
        with httpx.Client(timeout=45) as client:
            response = client.get(
                url,
                headers={"Authorization": f"Bearer {access_token}"},
            )
        if response.status_code == 401:
            raise ProviderAuthError("Komoot access token rejected")
        if response.status_code >= 400:
            raise ValueError(f"Komoot tour {external_id} not found")
        return self._listed(response.json())

    def fetch_track(self, access_token: str, listed: ListedActivity) -> TrackPayload:
        url = f"{KOMOOT_API}/tours/{listed.external_id}"
        with httpx.Client(timeout=45) as client:
            response = client.get(
                url,
                params={"_embedded": "coordinates"},
                headers={"Authorization": f"Bearer {access_token}", "Accept": "application/gpx+xml,application/hal+json"},
            )
        if response.status_code == 401:
            raise ProviderAuthError("Komoot access token rejected")
        content_type = response.headers.get("content-type", "")
        if "gpx" in content_type or response.content[:100].lstrip().startswith(b"<"):
            return TrackPayload(
                gpx_bytes=response.content,
                name=listed.name,
                sport_type=listed.sport_type,
                started_at=listed.started_at,
                duration_s=listed.duration_s,
                distance_m=listed.distance_m,
                elevation_m=listed.elevation_m,
            )
        if response.status_code >= 400:
            raise RuntimeError(f"Komoot track failed ({response.status_code}): {response.text}")
        gpx_url = f"{KOMOOT_API}/tours/{listed.external_id}.gpx"
        with httpx.Client(timeout=45) as client:
            gpx_response = client.get(
                gpx_url, headers={"Authorization": f"Bearer {access_token}"}
            )
        if gpx_response.status_code >= 400:
            raise RuntimeError(f"Komoot GPX download failed ({gpx_response.status_code})")
        return TrackPayload(
            gpx_bytes=gpx_response.content,
            name=listed.name,
            sport_type=listed.sport_type,
            started_at=listed.started_at,
            duration_s=listed.duration_s,
            distance_m=listed.distance_m,
            elevation_m=listed.elevation_m,
        )

    def _current_user_id(self, access_token: str) -> str:
        with httpx.Client(timeout=30) as client:
            response = client.get(
                f"{KOMOOT_API}/users/me",
                headers={"Authorization": f"Bearer {access_token}"},
            )
        if response.status_code >= 400:
            raise ProviderAuthError("Could not load Komoot profile")
        data = response.json()
        username = data.get("username") or data.get("id")
        if username is None:
            raise ProviderAuthError("Komoot profile missing id")
        return str(username)

    def _tokens_from_payload(self, data: dict) -> OAuthTokens:
        expires_at = None
        if data.get("expires_in"):
            expires_at = datetime.now(timezone.utc).replace(tzinfo=None)
            from datetime import timedelta

            expires_at = expires_at + timedelta(seconds=int(data["expires_in"]))
        user = data.get("user") or data
        return OAuthTokens(
            access_token=data["access_token"],
            refresh_token=data.get("refresh_token"),
            expires_at=expires_at,
            scopes=data.get("scope"),
            external_user_id=str(user.get("username") or user.get("id") or ""),
            display_name=user.get("display_name") or user.get("username"),
        )

    def _listed(self, row: dict) -> ListedActivity:
        sport = row.get("sport") or ""
        started = None
        if row.get("date"):
            try:
                started = datetime.fromisoformat(str(row["date"]).replace("Z", "+00:00")).replace(
                    tzinfo=None
                )
            except ValueError:
                started = None
        return ListedActivity(
            external_id=str(row.get("id")),
            name=row.get("name") or "Tour",
            sport_type=sport,
            started_at=started,
            duration_s=row.get("duration") or row.get("time_in_motion"),
            elapsed_s=_komoot_elapsed(row),
            distance_m=float(row["distance"]) if row.get("distance") is not None else None,
            elevation_m=float(row["elevation_up"]) if row.get("elevation_up") is not None else None,
            is_cycling=sport in CYCLING_SPORTS or sport.startswith("e-") and "hike" not in sport,
        )
