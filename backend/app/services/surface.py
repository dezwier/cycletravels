"""Group GraphHopper surface values and summarize them by distance."""

from __future__ import annotations

from typing import Optional

SURFACE_ORDER = (
    "paved",
    "gravel",
    "dirt",
    "grass",
    "sand",
    "cobble",
    "unknown",
)

_GROUPS = {
    "paved": "paved",
    "asphalt": "paved",
    "concrete": "paved",
    "concrete:lanes": "paved",
    "concrete:plates": "paved",
    "paving_stones": "paved",
    "chipseal": "paved",
    "gravel": "gravel",
    "fine_gravel": "gravel",
    "compacted": "gravel",
    "pebblestone": "gravel",
    "dirt": "dirt",
    "ground": "dirt",
    "earth": "dirt",
    "unpaved": "dirt",
    "mud": "dirt",
    "sand": "sand",
    "grass": "grass",
    "grass_paver": "grass",
    "cobblestone": "cobble",
    "cobblestone:flattened": "cobble",
    "sett": "cobble",
    "unhewn_cobblestone": "cobble",
}


def group_surface(raw: Optional[str]) -> str:
    if raw is None:
        return "unknown"
    key = str(raw).strip().lower().replace(" ", "_")
    if not key or key in {"missing", "other", "unknown"}:
        return "unknown"
    return _GROUPS.get(key, "unknown")


def surfaces_for_points(path: dict, count: int) -> list[str]:
    """Map GraphHopper ``details.surface`` intervals onto point indexes."""
    labels = ["unknown"] * count
    details = path.get("details") if isinstance(path, dict) else None
    spans = details.get("surface") if isinstance(details, dict) else None
    if not isinstance(spans, list):
        return labels
    for span in spans:
        if not isinstance(span, (list, tuple)) or len(span) < 3:
            continue
        try:
            start = int(span[0])
            end = int(span[1])
        except (TypeError, ValueError):
            continue
        label = group_surface(None if span[2] is None else str(span[2]))
        for index in range(max(0, start), min(count, max(end, start + 1))):
            labels[index] = label
    return labels


def surface_mix_from_samples(samples: list[dict]) -> list[dict]:
    """Distance share of each surface. Segment ``i -> i+1`` uses sample ``i``."""
    totals: dict[str, float] = {}
    total = 0.0
    for prev, curr in zip(samples, samples[1:]):
        try:
            length = float(curr["d_m"]) - float(prev["d_m"])
        except (KeyError, TypeError, ValueError):
            continue
        if length <= 0:
            continue
        label = group_surface(curr.get("surface"))
        totals[label] = totals.get(label, 0.0) + length
        total += length
    if total <= 0:
        return []
    mix: list[dict] = []
    for label in SURFACE_ORDER:
        distance = totals.get(label)
        if not distance:
            continue
        mix.append(
            {
                "surface": label,
                "distance_m": round(distance, 1),
                "fraction": round(distance / total, 4),
            }
        )
    return mix


def surface_profile_from_samples(
    samples: Optional[list],
    mix: Optional[list] = None,
) -> Optional[dict]:
    """``{mix, spans}`` when samples carry known surfaces; otherwise ``None``."""
    if not isinstance(samples, list) or not samples:
        return None
    if not any(
        isinstance(sample, dict) and sample.get("surface") not in (None, "", "unknown")
        for sample in samples
    ):
        return None
    resolved = mix if isinstance(mix, list) and mix else surface_mix_from_samples(samples)
    return {"mix": resolved, "spans": surface_spans(samples)}


def surface_spans(samples: list[dict]) -> list[dict]:
    """Start distance of each contiguous surface run."""
    spans: list[dict] = []
    for sample in samples:
        label = group_surface(sample.get("surface"))
        distance = float(sample.get("d_m") or 0)
        if spans and spans[-1]["surface"] == label:
            continue
        spans.append({"d_m": round(distance, 1), "surface": label})
    return spans


def apply_surface_spans(samples: list[dict], spans: list[dict]) -> list[dict]:
    if not spans:
        return [{**sample, "surface": group_surface(sample.get("surface"))} for sample in samples]
    painted: list[dict] = []
    span_index = 0
    for sample in samples:
        distance = float(sample.get("d_m") or 0)
        while (
            span_index + 1 < len(spans)
            and float(spans[span_index + 1]["d_m"]) <= distance
        ):
            span_index += 1
        painted.append({**sample, "surface": group_surface(spans[span_index].get("surface"))})
    return painted
