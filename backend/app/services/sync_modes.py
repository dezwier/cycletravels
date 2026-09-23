MODE_CHECK = "check"
MODE_DELTA = "delta"
MODE_EVENT = "event"
MODE_BACKFILL = "backfill"

VALID_MODES = (MODE_CHECK, MODE_DELTA, MODE_EVENT, MODE_BACKFILL)

PRIORITY_SWEEP = 0
PRIORITY_AUTO = 10
PRIORITY_EVENT = 15
PRIORITY_MANUAL = 20

MODE_RANK = {
    MODE_CHECK: 0,
    MODE_DELTA: 1,
    MODE_EVENT: 1,
    MODE_BACKFILL: 2,
}

PROVIDER_LABELS = {
    "strava": "Strava",
    "komoot": "Komoot",
    "apple_health": "Apple Health",
    "upload": "uploaded",
}


def stronger_mode(current: str | None, incoming: str | None) -> str:
    left = current if current in MODE_RANK else MODE_DELTA
    right = incoming if incoming in MODE_RANK else MODE_DELTA
    return left if MODE_RANK[left] >= MODE_RANK[right] else right


def provider_label(slug: str) -> str:
    return PROVIDER_LABELS.get(slug, slug)
