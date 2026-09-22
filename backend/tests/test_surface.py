from app.services.surface import (
    group_surface,
    surface_mix_from_samples,
    surface_profile_from_samples,
)


def test_group_surface_folds_osm_values():
    assert group_surface("ASPHALT") == "paved"
    assert group_surface("fine_gravel") == "gravel"
    assert group_surface("missing") == "unknown"
    assert group_surface(None) == "unknown"
    assert group_surface("cobblestone") == "cobble"


def test_surface_mix_uses_segment_distance():
    samples = [
        {"d_m": 0, "surface": "paved"},
        {"d_m": 75, "surface": "paved"},
        {"d_m": 100, "surface": "dirt"},
    ]
    mix = surface_mix_from_samples(samples)
    by_name = {item["surface"]: item for item in mix}
    assert by_name["paved"]["distance_m"] == 75
    assert by_name["dirt"]["distance_m"] == 25
    assert by_name["paved"]["fraction"] == 0.75


def test_surface_profile_from_samples_needs_known_surface():
    unknown = [
        {"d_m": 0, "surface": "unknown"},
        {"d_m": 10, "surface": "unknown"},
    ]
    assert surface_profile_from_samples(unknown) is None
    samples = [
        {"d_m": 0, "surface": "paved"},
        {"d_m": 40, "surface": "gravel"},
    ]
    cached = surface_profile_from_samples(samples)
    assert cached is not None
    assert [span["surface"] for span in cached["spans"]] == ["paved", "gravel"]
    assert cached["mix"]
