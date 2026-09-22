from uuid import uuid4

from app.schemas.track_detail import TrackDetail
from app.services.track_detail import _payload


def test_payload_exposes_id_for_track_detail():
    route_id = uuid4()
    detail = _payload(
        kind="route",
        id=route_id,
        name="Canal",
        distance_m=3200,
        duration_s=900,
        elevation_m=40,
        elevation_loss_m=12,
        coordinates=[[4.0, 51.0], [4.1, 51.1]],
        waypoints=[[4.0, 51.0], [4.1, 51.1]],
        elevation_profile=[],
        surface_mix=[],
        builder_prefs=None,
        min_lat=51.0,
        max_lat=51.1,
        min_lng=4.0,
        max_lng=4.1,
    )
    parsed = TrackDetail(**detail)
    assert parsed.id == route_id
    assert parsed.kind == "route"
    assert parsed.name == "Canal"
    assert "row_id" not in detail
