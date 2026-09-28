from __future__ import annotations

import base64
import json
from dataclasses import dataclass, field
from datetime import datetime, timezone
from typing import Any, Iterable, Optional
from uuid import UUID

DEFAULT_LIMIT = 30
MAX_LIMIT = 100


def naive_utc(value: datetime) -> datetime:
    if value.tzinfo is not None:
        return value.astimezone(timezone.utc).replace(tzinfo=None)
    return value


def isoformat_utc(value: Optional[datetime]) -> Optional[str]:
    if value is None:
        return None
    return naive_utc(value).isoformat() + "Z"


@dataclass(frozen=True)
class ActivityListFilters:
    name: Optional[str] = None
    started_after: Optional[datetime] = None
    started_before: Optional[datetime] = None
    min_distance_m: Optional[float] = None
    max_distance_m: Optional[float] = None
    min_duration_s: Optional[int] = None
    max_duration_s: Optional[int] = None
    sport_types: tuple[str, ...] = field(default_factory=tuple)
    story_ids: tuple[UUID, ...] = field(default_factory=tuple)


def clamp_limit(limit: Optional[int]) -> int:
    if limit is None:
        return DEFAULT_LIMIT
    return max(1, min(int(limit), MAX_LIMIT))


def encode_cursor(started_at: Optional[datetime], activity_id: UUID | str) -> str:
    payload = {
        "t": isoformat_utc(started_at),
        "id": str(activity_id),
    }
    raw = json.dumps(payload, separators=(",", ":")).encode("utf-8")
    return base64.urlsafe_b64encode(raw).decode("ascii").rstrip("=")


def decode_cursor(cursor: str) -> tuple[Optional[datetime], UUID]:
    padded = cursor + "=" * (-len(cursor) % 4)
    try:
        payload = json.loads(base64.urlsafe_b64decode(padded.encode("ascii")))
        started_raw = payload.get("t")
        started_at = None
        if started_raw:
            parsed = datetime.fromisoformat(str(started_raw).replace("Z", "+00:00"))
            started_at = naive_utc(parsed)
        return started_at, UUID(str(payload["id"]))
    except (ValueError, TypeError, KeyError, json.JSONDecodeError) as exc:
        raise ValueError("Invalid cursor") from exc


def _ilike_pattern(name: str) -> str:
    escaped = name.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")
    return f"%{escaped}%"


def matches_filters(row: Any, filters: ActivityListFilters) -> bool:
    if getattr(row, "duplicate_of_id", None) is not None:
        return False
    name = filters.name.strip() if filters.name else ""
    if name:
        row_name = (getattr(row, "name", None) or "").lower()
        if name.lower() not in row_name:
            return False
    started = getattr(row, "started_at", None)
    if started is not None:
        started = naive_utc(started)
    after = naive_utc(filters.started_after) if filters.started_after else None
    before = naive_utc(filters.started_before) if filters.started_before else None
    if after is not None:
        if started is None or started < after:
            return False
    if before is not None:
        if started is None or started > before:
            return False
    distance = getattr(row, "distance_m", None)
    if filters.min_distance_m is not None:
        if distance is None or float(distance) < float(filters.min_distance_m):
            return False
    if filters.max_distance_m is not None:
        if distance is None or float(distance) > float(filters.max_distance_m):
            return False
    duration = getattr(row, "duration_s", None)
    if filters.min_duration_s is not None:
        if duration is None or int(duration) < int(filters.min_duration_s):
            return False
    if filters.max_duration_s is not None:
        if duration is None or int(duration) > int(filters.max_duration_s):
            return False
    if filters.sport_types:
        sport = (getattr(row, "sport_type", None) or "").strip()
        if sport not in filters.sport_types:
            return False
    if filters.story_ids:
        story_id = getattr(row, "story_id", None)
        if story_id is None:
            return False
        allowed = {str(value) for value in filters.story_ids}
        if str(story_id) not in allowed:
            return False
    return True


def activities_for_assign(
    rows: Iterable[Any],
    *,
    select_all: bool,
    activity_ids: list[UUID],
    exclude_ids: list[UUID],
    filters: ActivityListFilters,
) -> list[Any]:
    if select_all:
        excluded = {str(item) for item in exclude_ids}
        return [
            row
            for row in rows
            if matches_filters(row, filters) and str(row.id) not in excluded
        ]
    wanted = {str(item) for item in activity_ids}
    return [
        row
        for row in rows
        if str(row.id) in wanted and getattr(row, "duplicate_of_id", None) is None
    ]


def recency_sort(rows: list[Any]) -> list[Any]:
    dated: list[Any] = []
    undated: list[Any] = []
    for row in rows:
        if getattr(row, "started_at", None) is None:
            undated.append(row)
        else:
            dated.append(row)
    dated.sort(key=lambda r: (naive_utc(r.started_at), r.id), reverse=True)
    undated.sort(key=lambda r: r.id, reverse=True)
    return dated + undated


def chronology_sort(rows: list[Any]) -> list[Any]:
    dated: list[Any] = []
    undated: list[Any] = []
    for row in rows:
        if getattr(row, "started_at", None) is None:
            undated.append(row)
        else:
            dated.append(row)
    dated.sort(key=lambda r: (naive_utc(r.started_at), r.id))
    undated.sort(key=lambda r: r.id)
    return dated + undated


def sort_key(row: Any) -> tuple:
    """Ascending key matching recency_sort when reverse=False is not used.

    Prefer recency_sort for ordering lists.
    """
    started = getattr(row, "started_at", None)
    row_id = getattr(row, "id")
    if started is None:
        return (1, datetime.min, row_id)
    return (0, naive_utc(started), row_id)


def _comes_after_cursor(
    row: Any,
    cursor_started: Optional[datetime],
    cursor_id: UUID,
    *,
    ascending: bool = False,
) -> bool:
    started = getattr(row, "started_at", None)
    if started is not None:
        started = naive_utc(started)
    row_id = getattr(row, "id")
    if ascending:
        if cursor_started is not None:
            if started is None:
                return True
            if started > cursor_started:
                return True
            if started == cursor_started and row_id > cursor_id:
                return True
            return False
        if started is not None:
            return False
        return row_id > cursor_id
    if cursor_started is not None:
        if started is None:
            return True
        if started < cursor_started:
            return True
        if started == cursor_started and row_id < cursor_id:
            return True
        return False
    if started is not None:
        return False
    return row_id < cursor_id


PREVIEW_POINT_CAP = 36


def _story_title(story: Any) -> Optional[str]:
    if story is None:
        return None
    title = getattr(story, "title", None)
    if not isinstance(title, str):
        return None
    trimmed = title.strip()
    return trimmed or None


def preview_coordinates(
    geometry: Any, max_points: int = PREVIEW_POINT_CAP
) -> Optional[list[list[float]]]:
    coords = None
    if isinstance(geometry, dict):
        raw = geometry.get("coordinates")
        geom_type = geometry.get("type")
        if geom_type == "LineString":
            coords = raw
        elif geom_type == "MultiLineString" and isinstance(raw, list):
            coords = [point for line in raw if isinstance(line, list) for point in line]
    if not isinstance(coords, list):
        return None
    cleaned: list[list[float]] = []
    for point in coords:
        if not isinstance(point, (list, tuple)) or len(point) < 2:
            continue
        try:
            cleaned.append([float(point[0]), float(point[1])])
        except (TypeError, ValueError):
            continue
    if len(cleaned) < 2:
        return None
    if len(cleaned) <= max_points:
        return cleaned
    last_index = len(cleaned) - 1
    step = last_index / (max_points - 1)
    sampled = [cleaned[round(index * step)] for index in range(max_points - 1)]
    sampled.append(cleaned[-1])
    return sampled


def preview_polylines(
    geometry: Any, max_points: int = PREVIEW_POINT_CAP
) -> list[list[list[float]]]:
    """Downsample each line separately so MultiLineString rides stay unstitched."""
    lines: list[Any] = []
    if isinstance(geometry, dict):
        raw = geometry.get("coordinates")
        geom_type = geometry.get("type")
        if geom_type == "LineString":
            lines = [raw]
        elif geom_type == "MultiLineString" and isinstance(raw, list):
            lines = raw
    result: list[list[list[float]]] = []
    for line in lines:
        sampled = preview_coordinates(
            {"type": "LineString", "coordinates": line}, max_points
        )
        if sampled:
            result.append(sampled)
    return result


def _media_time(value: Optional[datetime]) -> datetime:
    if value is None:
        return datetime.min
    return naive_utc(value)


def media_sort_key(row: Any) -> tuple:
    order = getattr(row, "sort_order", None)
    if order is None:
        order = 0
    return (
        order,
        _media_time(getattr(row, "captured_at", None)),
        _media_time(getattr(row, "created_at", None)),
        str(getattr(row, "id", "")),
    )


def earliest_media(rows: Iterable[Any]) -> Optional[Any]:
    """First photo or video, in the same order as the ride gallery."""
    chosen = None
    chosen_key = None
    for row in rows:
        key = media_sort_key(row)
        if chosen_key is None or key < chosen_key:
            chosen = row
            chosen_key = key
    return chosen


def card_cover(rows: Iterable[Any]) -> Optional[Any]:
    """First item in the ride gallery, including videos."""
    return earliest_media(rows)


def media_cover(cover: Any) -> Optional[dict]:
    if cover is None:
        return None
    if isinstance(cover, dict):
        kind = cover.get("kind")
        url = cover.get("url")
        filename = cover.get("filename")
    else:
        kind = getattr(cover, "kind", None)
        url = getattr(cover, "url", None)
        filename = getattr(cover, "filename", None)
    if isinstance(kind, str) and kind and isinstance(url, str) and url:
        return {"kind": kind, "url": url}
    if not isinstance(kind, str) or not kind:
        return None
    if not isinstance(filename, str) or not filename:
        return None
    from app.core.config import settings

    return {
        "kind": kind,
        "url": f"{settings.API_V1_STR}/activities/media/files/{filename}",
    }


def cover_media_by_activity(session: Any, activity_ids: Iterable[Any]) -> dict:
    ids = [activity_id for activity_id in activity_ids if activity_id is not None]
    if not ids or session is None:
        return {}
    from app.models.activity_media import ActivityMedia

    rows = (
        session.query(ActivityMedia)
        .filter(ActivityMedia.activity_id.in_(ids))
        .all()
    )
    grouped: dict = {}
    for row in rows:
        grouped.setdefault(row.activity_id, []).append(row)
    return {
        activity_id: card_cover(items)
        for activity_id, items in grouped.items()
        if items
    }


def activity_to_list_item(row: Any, cover: Any = None) -> dict:
    story = getattr(row, "story", None)
    route_color = getattr(story, "route_color", None) if story is not None else None
    resolved_cover = cover if cover is not None else getattr(row, "cover_media", None)
    return {
        "id": str(row.id),
        "name": row.name,
        "provider": row.provider,
        "sport_type": row.sport_type,
        "started_at": isoformat_utc(getattr(row, "started_at", None)),
        "distance_m": row.distance_m,
        "duration_s": row.duration_s,
        "elapsed_s": getattr(row, "elapsed_s", None),
        "elevation_m": row.elevation_m,
        "min_lat": getattr(row, "min_lat", None),
        "max_lat": getattr(row, "max_lat", None),
        "min_lng": getattr(row, "min_lng", None),
        "max_lng": getattr(row, "max_lng", None),
        "story_id": str(row.story_id) if getattr(row, "story_id", None) else None,
        "story_title": _story_title(story),
        "route_color": route_color,
        "preview": preview_coordinates(getattr(row, "geometry_simplified", None)),
        "media": media_cover(resolved_cover),
    }


def paginate_rows(
    rows: Iterable[Any],
    filters: ActivityListFilters,
    *,
    limit: int = DEFAULT_LIMIT,
    cursor: Optional[str] = None,
    ascending: bool = False,
) -> dict:
    limit = clamp_limit(limit)
    matched = [row for row in rows if matches_filters(row, filters)]
    total = len(matched)
    distance_m = 0.0
    duration_s = 0
    for row in matched:
        distance = getattr(row, "distance_m", None)
        if distance is not None:
            distance_m += float(distance)
        seconds = getattr(row, "duration_s", None)
        if seconds is not None:
            duration_s += int(seconds)
    matched = chronology_sort(matched) if ascending else recency_sort(matched)
    if cursor:
        cursor_started, cursor_id = decode_cursor(cursor)
        matched = [
            row
            for row in matched
            if _comes_after_cursor(
                row, cursor_started, cursor_id, ascending=ascending
            )
        ]
    page = matched[:limit]
    next_cursor = None
    if len(matched) > limit:
        last = page[-1]
        next_cursor = encode_cursor(getattr(last, "started_at", None), last.id)
    return {
        "items": [activity_to_list_item(row) for row in page],
        "next_cursor": next_cursor,
        "total": total,
        "distance_m": distance_m,
        "duration_s": duration_s,
    }


def facets_from_rows(rows: Iterable[Any]) -> dict:
    started: list[datetime] = []
    distances: list[float] = []
    durations: list[int] = []
    sports: set[str] = set()
    stories: dict[str, str] = {}
    for row in rows:
        if getattr(row, "duplicate_of_id", None) is not None:
            continue
        value = getattr(row, "started_at", None)
        if value is not None:
            started.append(naive_utc(value))
        distance = getattr(row, "distance_m", None)
        if distance is not None:
            distances.append(float(distance))
        duration = getattr(row, "duration_s", None)
        if duration is not None:
            durations.append(int(duration))
        sport = (getattr(row, "sport_type", None) or "").strip()
        if sport:
            sports.add(sport)
        story_id = getattr(row, "story_id", None)
        if story_id is not None:
            story = getattr(row, "story", None)
            title = getattr(story, "title", None) if story is not None else None
            if not isinstance(title, str) or not title.strip():
                title = "Untitled"
            stories[str(story_id)] = title.strip()
    return {
        "min_started_at": isoformat_utc(min(started) if started else None),
        "max_started_at": isoformat_utc(max(started) if started else None),
        "min_distance_m": min(distances) if distances else None,
        "max_distance_m": max(distances) if distances else None,
        "min_duration_s": min(durations) if durations else None,
        "max_duration_s": max(durations) if durations else None,
        "sport_types": sorted(sports),
        "stories": sorted(
            ({"id": story_id, "title": title} for story_id, title in stories.items()),
            key=lambda item: item["title"].lower(),
        ),
    }


def _canonical_query(db: Any, profile_id: UUID) -> Any:
    from app.models.user_activity import UserActivity

    return db.query(UserActivity).filter(
        UserActivity.profile_id == profile_id,
        UserActivity.duplicate_of_id.is_(None),
    )


def apply_filters(query: Any, filters: ActivityListFilters) -> Any:
    from app.models.user_activity import UserActivity

    name = filters.name.strip() if filters.name else ""
    if name:
        query = query.filter(
            UserActivity.name.ilike(_ilike_pattern(name), escape="\\")
        )
    if filters.started_after is not None:
        query = query.filter(UserActivity.started_at >= naive_utc(filters.started_after))
    if filters.started_before is not None:
        query = query.filter(UserActivity.started_at <= naive_utc(filters.started_before))
    if filters.min_distance_m is not None:
        query = query.filter(UserActivity.distance_m >= filters.min_distance_m)
    if filters.max_distance_m is not None:
        query = query.filter(UserActivity.distance_m <= filters.max_distance_m)
    if filters.min_duration_s is not None:
        query = query.filter(UserActivity.duration_s >= filters.min_duration_s)
    if filters.max_duration_s is not None:
        query = query.filter(UserActivity.duration_s <= filters.max_duration_s)
    if filters.sport_types:
        query = query.filter(UserActivity.sport_type.in_(list(filters.sport_types)))
    if filters.story_ids:
        query = query.filter(UserActivity.story_id.in_(list(filters.story_ids)))
    return query


def _apply_cursor(query: Any, cursor: str, *, ascending: bool = False) -> Any:
    from sqlalchemy import and_, or_
    from app.models.user_activity import UserActivity

    cursor_started, cursor_id = decode_cursor(cursor)
    if ascending:
        if cursor_started is not None:
            return query.filter(
                or_(
                    UserActivity.started_at > cursor_started,
                    and_(
                        UserActivity.started_at == cursor_started,
                        UserActivity.id > cursor_id,
                    ),
                    UserActivity.started_at.is_(None),
                )
            )
        return query.filter(
            and_(
                UserActivity.started_at.is_(None),
                UserActivity.id > cursor_id,
            )
        )
    if cursor_started is not None:
        return query.filter(
            or_(
                UserActivity.started_at < cursor_started,
                and_(
                    UserActivity.started_at == cursor_started,
                    UserActivity.id < cursor_id,
                ),
                UserActivity.started_at.is_(None),
            )
        )
    return query.filter(
        and_(
            UserActivity.started_at.is_(None),
            UserActivity.id < cursor_id,
        )
    )


def _paginated_activity_items(
    filtered_query: Any,
    *,
    limit: int = DEFAULT_LIMIT,
    cursor: Optional[str] = None,
    ascending: bool = False,
) -> dict:
    from sqlalchemy import asc, desc, func, nullslast
    from sqlalchemy.orm import joinedload
    from app.models.user_activity import UserActivity

    limit = clamp_limit(limit)
    total = filtered_query.with_entities(func.count(UserActivity.id)).scalar() or 0
    summed = filtered_query.with_entities(
        func.coalesce(func.sum(UserActivity.distance_m), 0),
        func.coalesce(func.sum(UserActivity.duration_s), 0),
    ).one()
    distance_m = float(summed[0] or 0)
    duration_s = int(summed[1] or 0)
    if ascending:
        page_query = filtered_query.options(joinedload(UserActivity.story)).order_by(
            nullslast(asc(UserActivity.started_at)),
            asc(UserActivity.id),
        )
    else:
        page_query = filtered_query.options(joinedload(UserActivity.story)).order_by(
            nullslast(desc(UserActivity.started_at)),
            desc(UserActivity.id),
        )
    if cursor:
        page_query = _apply_cursor(page_query, cursor, ascending=ascending)
    rows = page_query.limit(limit + 1).all()
    next_cursor = None
    if len(rows) > limit:
        last = rows[limit - 1]
        next_cursor = encode_cursor(last.started_at, last.id)
        rows = rows[:limit]
    covers = cover_media_by_activity(
        getattr(page_query, "session", None),
        [row.id for row in rows],
    )
    return {
        "items": [
            activity_to_list_item(row, cover=covers.get(row.id)) for row in rows
        ],
        "next_cursor": next_cursor,
        "total": int(total),
        "distance_m": distance_m,
        "duration_s": duration_s,
    }


def list_activities(
    db: Any,
    profile_id: UUID,
    filters: ActivityListFilters,
    *,
    limit: int = DEFAULT_LIMIT,
    cursor: Optional[str] = None,
) -> dict:
    filtered = apply_filters(_canonical_query(db, profile_id), filters)
    return _paginated_activity_items(filtered, limit=limit, cursor=cursor)


def list_story_activities(
    db: Any,
    story_id: UUID,
    *,
    limit: int = DEFAULT_LIMIT,
    cursor: Optional[str] = None,
) -> dict:
    from app.models.user_activity import UserActivity

    filtered = db.query(UserActivity).filter(
        UserActivity.story_id == story_id,
        UserActivity.duplicate_of_id.is_(None),
    )
    return _paginated_activity_items(
        filtered, limit=limit, cursor=cursor, ascending=True
    )


def map_rows(
    rows: Iterable[Any],
    filters: ActivityListFilters,
    *,
    after: Optional[datetime] = None,
) -> list[Any]:
    """In-memory map overlay selection: canonical filtered rides with geometry."""
    after_utc = naive_utc(after) if after is not None else None
    out: list[Any] = []
    for row in rows:
        if not matches_filters(row, filters):
            continue
        if getattr(row, "geometry_simplified", None) is None:
            continue
        if after_utc is not None:
            created = getattr(row, "created_at", None)
            if created is None or naive_utc(created) <= after_utc:
                continue
        out.append(row)
    out.sort(key=lambda row: (getattr(row, "created_at", None) is None, getattr(row, "created_at", None), str(getattr(row, "id", ""))))
    return out


def map_activity_rows(
    db: Any,
    profile_id: UUID,
    filters: ActivityListFilters,
    *,
    after: Optional[datetime] = None,
) -> list[Any]:
    from sqlalchemy.orm import joinedload
    from app.models.user_activity import UserActivity

    q = (
        apply_filters(_canonical_query(db, profile_id), filters)
        .options(joinedload(UserActivity.story))
        .filter(
            UserActivity.geometry_simplified.isnot(None),
        )
    )
    if after is not None:
        q = q.filter(UserActivity.created_at > naive_utc(after))
    return q.order_by(UserActivity.created_at.asc()).all()


def activity_facets(db: Any, profile_id: UUID) -> dict:
    from sqlalchemy import func
    from app.models.story import Story
    from app.models.user_activity import UserActivity

    base = _canonical_query(db, profile_id)
    stats = base.with_entities(
        func.min(UserActivity.started_at),
        func.max(UserActivity.started_at),
        func.min(UserActivity.distance_m),
        func.max(UserActivity.distance_m),
        func.min(UserActivity.duration_s),
        func.max(UserActivity.duration_s),
    ).one()
    sports = (
        base.with_entities(UserActivity.sport_type)
        .filter(
            UserActivity.sport_type.isnot(None),
            UserActivity.sport_type != "",
        )
        .distinct()
        .all()
    )
    story_rows = (
        base.join(Story, Story.id == UserActivity.story_id)
        .with_entities(Story.id, Story.title)
        .distinct()
        .order_by(Story.title.asc())
        .all()
    )
    return {
        "min_started_at": isoformat_utc(stats[0]),
        "max_started_at": isoformat_utc(stats[1]),
        "min_distance_m": float(stats[2]) if stats[2] is not None else None,
        "max_distance_m": float(stats[3]) if stats[3] is not None else None,
        "min_duration_s": int(stats[4]) if stats[4] is not None else None,
        "max_duration_s": int(stats[5]) if stats[5] is not None else None,
        "sport_types": sorted({row[0] for row in sports if row[0]}),
        "stories": [
            {"id": str(row[0]), "title": row[1]}
            for row in story_rows
            if row[0] is not None and row[1]
        ],
    }

