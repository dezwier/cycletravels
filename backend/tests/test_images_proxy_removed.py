def test_no_open_image_proxy():
    """GET /images/proxy fetched any URL for anyone (Railway's private network included); the
    app never called it."""
    from app.main import app

    paths = app.openapi()["paths"]
    assert any(p.endswith("/images/upload") for p in paths)  # the schema lists this router
    assert not [p for p in paths if p.endswith("/images/proxy")]
