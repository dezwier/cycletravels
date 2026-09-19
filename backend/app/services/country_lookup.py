from __future__ import annotations

from typing import Optional

_cache: dict[tuple[float, float], Optional[str]] = {}


def country_code_for(lat: Optional[float], lng: Optional[float]) -> Optional[str]:
    """ISO-2 country for a start point, or None if unknown."""
    if lat is None or lng is None:
        return None
    key = (round(float(lat), 3), round(float(lng), 3))
    if key in _cache:
        return _cache[key]
    code: Optional[str] = None
    try:
        import reverse_geocode

        result = reverse_geocode.get((float(lat), float(lng)))
        raw = (result or {}).get("country_code")
        if raw:
            code = str(raw).upper()[:2]
    except Exception:
        code = None
    _cache[key] = code
    return code
