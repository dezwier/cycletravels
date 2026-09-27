"""Countries and 1 km cells crossed by ride tracks.

Country outlines live in ``app/data/countries.geojson`` (Natural Earth 110m
admin-0, reduced to ``iso_a2``). The kilometre grid is:

    i = floor(lat / (1/111.32))
    lng step for that row = (1/111.32) / max(cos(lat_center), 0.01)
    j = floor(lng / lng_step)
"""

from __future__ import annotations

import json
import math
from dataclasses import dataclass
from pathlib import Path
from typing import Iterable, Optional

KM_PER_DEGREE = 111.32
LAT_STEP = 1.0 / KM_PER_DEGREE
_SAMPLE_KM = 1.0
_EARTH_RADIUS_KM = 6371.0

_INDEX: Optional[list["_Poly"]] = None


@dataclass(frozen=True)
class _Poly:
    code: str
    min_lng: float
    max_lng: float
    min_lat: float
    max_lat: float
    rings: tuple[tuple[tuple[float, float], ...], ...]


def _lng_step(lat_center: float) -> float:
    cos_lat = math.cos(math.radians(lat_center))
    return LAT_STEP / max(cos_lat, 0.01)


def cell_index(lat: float, lng: float) -> tuple[int, int]:
    i = math.floor(lat / LAT_STEP)
    lat_center = (i + 0.5) * LAT_STEP
    j = math.floor(lng / _lng_step(lat_center))
    return i, j


def cell_center(lat_index: int, lng_index: int) -> tuple[float, float]:
    lat = (lat_index + 0.5) * LAT_STEP
    lng = (lng_index + 0.5) * _lng_step(lat)
    return lat, lng


def haversine_km(lat1: float, lng1: float, lat2: float, lng2: float) -> float:
    p1 = math.radians(lat1)
    p2 = math.radians(lat2)
    dp = math.radians(lat2 - lat1)
    dl = math.radians(lng2 - lng1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * _EARTH_RADIUS_KM * math.asin(min(1.0, math.sqrt(a)))


def densify(points: list[tuple[float, float]], step_km: float = _SAMPLE_KM) -> list[tuple[float, float]]:
    """Insert points about every ``step_km``. Coordinates are ``(lng, lat)``."""
    if not points:
        return []
    out = [points[0]]
    for lng2, lat2 in points[1:]:
        lng1, lat1 = out[-1]
        dist = haversine_km(lat1, lng1, lat2, lng2)
        if dist <= step_km:
            out.append((lng2, lat2))
            continue
        steps = max(1, math.ceil(dist / step_km))
        for step in range(1, steps + 1):
            t = step / steps
            out.append((lng1 + (lng2 - lng1) * t, lat1 + (lat2 - lat1) * t))
    return out


def _polygons(geometry: dict) -> Iterable[list]:
    typ = geometry.get("type")
    coords = geometry.get("coordinates") or []
    if typ == "Polygon":
        yield coords
    elif typ == "MultiPolygon":
        yield from coords


def index_from_features(features: Iterable[dict]) -> list[_Poly]:
    polys: list[_Poly] = []
    for feature in features:
        code = (feature.get("properties") or {}).get("iso_a2")
        if not isinstance(code, str) or len(code) != 2 or not code.isalpha():
            continue
        geometry = feature.get("geometry") or {}
        if not isinstance(geometry, dict):
            continue
        for raw_rings in _polygons(geometry):
            rings: list[tuple[tuple[float, float], ...]] = []
            for ring in raw_rings:
                pts = tuple(
                    (float(pt[0]), float(pt[1]))
                    for pt in ring
                    if isinstance(pt, (list, tuple)) and len(pt) >= 2
                )
                if len(pts) >= 3:
                    rings.append(pts)
            if not rings:
                continue
            lngs = [pt[0] for ring in rings for pt in ring]
            lats = [pt[1] for ring in rings for pt in ring]
            polys.append(
                _Poly(
                    code.upper(),
                    min(lngs),
                    max(lngs),
                    min(lats),
                    max(lats),
                    tuple(rings),
                )
            )
    return polys


def load_country_index() -> list[_Poly]:
    global _INDEX
    if _INDEX is None:
        path = Path(__file__).resolve().parents[1] / "data" / "countries.geojson"
        data = json.loads(path.read_text())
        _INDEX = index_from_features(data["features"])
    return _INDEX


def _ring_contains(lng: float, lat: float, ring: tuple[tuple[float, float], ...]) -> bool:
    inside = False
    j = len(ring) - 1
    for i, (xi, yi) in enumerate(ring):
        xj, yj = ring[j]
        if (yi > lat) != (yj > lat) and lng < (xj - xi) * (lat - yi) / (yj - yi) + xi:
            inside = not inside
        j = i
    return inside


def country_code_at(lat: float, lng: float, index: Iterable[_Poly]) -> Optional[str]:
    for poly in index:
        if lng < poly.min_lng or lng > poly.max_lng or lat < poly.min_lat or lat > poly.max_lat:
            continue
        inside = False
        for ring in poly.rings:
            if _ring_contains(lng, lat, ring):
                inside = not inside
        if inside:
            return poly.code
    return None


def _line_coords(line: object) -> list[tuple[float, float]]:
    if not isinstance(line, list):
        return []
    points: list[tuple[float, float]] = []
    for pt in line:
        if not isinstance(pt, (list, tuple)) or len(pt) < 2:
            continue
        points.append((float(pt[0]), float(pt[1])))
    return points


def _lines(geometry: object) -> Iterable[list[tuple[float, float]]]:
    if not isinstance(geometry, dict):
        return
    typ = geometry.get("type")
    coords = geometry.get("coordinates")
    if typ == "LineString":
        line = _line_coords(coords)
        if line:
            yield line
    elif typ == "MultiLineString" and isinstance(coords, list):
        for raw in coords:
            line = _line_coords(raw)
            if line:
                yield line


def exploration_from_geometries(
    geometries: Iterable[object],
    index: Optional[list[_Poly]] = None,
) -> dict:
    """ISO codes and ``[lat_index, lng_index]`` cells touched by the tracks."""
    polygons = load_country_index() if index is None else index
    countries: set[str] = set()
    cells: set[tuple[int, int]] = set()
    for geometry in geometries:
        for line in _lines(geometry):
            for lng, lat in densify(line):
                cells.add(cell_index(lat, lng))
                code = country_code_at(lat, lng, polygons)
                if code:
                    countries.add(code)
    return {
        "country_codes": sorted(countries),
        "cells": [list(pair) for pair in sorted(cells)],
    }
