from app.services.gpx_parse import MAP_POINT_CAP, TrackPoint, simplify_points


def _line(count: int, *, zigzag_m: float = 0) -> list[TrackPoint]:
    # ~10 m east per step around Belgium.
    points = []
    lat0, lng0 = 51.0, 4.0
    dlat = zigzag_m / 111320.0
    dlng = 10.0 / (111320.0 * 0.63)
    for i in range(count):
        lat = lat0 + (dlat if i % 2 else -dlat)
        lng = lng0 + i * dlng
        points.append(TrackPoint(lat=lat, lng=lng))
    return points


def test_straight_line_collapses_to_endpoints():
    points = _line(80, zigzag_m=0)
    out = simplify_points(points)
    assert len(out) == 2
    assert out[0].lat == points[0].lat
    assert out[-1].lng == points[-1].lng


def test_wiggly_track_keeps_more_than_old_200_cap():
    points = _line(400, zigzag_m=40)
    out = simplify_points(points)
    assert len(out) > 200
    assert out[0].lat == points[0].lat
    assert out[-1].lng == points[-1].lng


def test_point_cap_still_applies():
    points = _line(2500, zigzag_m=80)
    out = simplify_points(points)
    assert 2 <= len(out) <= MAP_POINT_CAP
    assert out[-1].lng == points[-1].lng
