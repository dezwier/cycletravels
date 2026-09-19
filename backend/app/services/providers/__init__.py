from app.services.providers.base import ActivityProvider, ProviderNotConfigured
from app.services.providers.komoot import KomootProvider
from app.services.providers.strava import StravaProvider

_PROVIDERS: dict[str, ActivityProvider] = {
    "strava": StravaProvider(),
    "komoot": KomootProvider(),
}

SUPPORTED_PROVIDERS = ("strava", "komoot", "upload")
OAUTH_PROVIDERS = ("strava", "komoot")


def get_provider(slug: str) -> ActivityProvider:
    provider = _PROVIDERS.get(slug)
    if provider is None:
        raise ProviderNotConfigured(f"Unknown provider: {slug}")
    return provider
