from app.services.providers.base import ActivityProvider, ProviderNotConfigured
from app.services.providers.komoot import KomootProvider
from app.services.providers.strava import StravaProvider

_PROVIDERS: dict[str, ActivityProvider] = {
    "strava": StravaProvider(),
    "komoot": KomootProvider(),
}

SUPPORTED_PROVIDERS = ("strava", "komoot", "upload", "apple_health")
OAUTH_PROVIDERS = ("strava", "komoot")
CLIENT_PROVIDERS = ("apple_health",)
ALL_IMPORT_PROVIDERS = SUPPORTED_PROVIDERS


def get_provider(slug: str) -> ActivityProvider:
    provider = _PROVIDERS.get(slug)
    if provider is None:
        raise ProviderNotConfigured(f"Unknown provider: {slug}")
    return provider
