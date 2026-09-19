from datetime import datetime, timezone

from app.services.providers.strava_rate_limit import (
    DAILY_KIND,
    SHORT_KIND,
    next_daily_reset,
    next_short_reset,
    rate_limit_error,
)


def test_short_reset_lands_on_quarter_hours():
    now = datetime(2026, 9, 19, 13, 14, 40, tzinfo=timezone.utc)
    reset = next_short_reset(now)
    assert reset.minute == 15
    assert reset.second == 5
    assert reset.hour == 13


def test_short_reset_at_exact_boundary_goes_to_next():
    now = datetime(2026, 9, 19, 13, 15, 0, tzinfo=timezone.utc)
    reset = next_short_reset(now)
    assert (reset.hour, reset.minute) == (13, 30)


def test_daily_reset_is_next_midnight_utc():
    now = datetime(2026, 9, 19, 22, 10, tzinfo=timezone.utc)
    reset = next_daily_reset(now)
    assert reset.date().isoformat() == "2026-09-20"
    assert (reset.hour, reset.minute, reset.second) == (0, 0, 5)


def test_429_without_headers_uses_short_window():
    error = rate_limit_error(
        status_code=429,
        headers={},
        body='{"message":"Rate Limit Exceeded","errors":[{"code":"exceeded"}]}',
        now=datetime(2026, 9, 19, 13, 14, tzinfo=timezone.utc),
    )
    assert error is not None
    assert error.kind == SHORT_KIND
    assert "Rate Limit Exceeded" in str(error)
    assert error.retry_at.minute == 15


def test_daily_header_uses_midnight():
    error = rate_limit_error(
        status_code=429,
        headers={"X-RateLimit-Usage": "80,1000", "X-RateLimit-Limit": "100,1000"},
        body='{"message":"Rate Limit Exceeded"}',
        now=datetime(2026, 9, 19, 13, 14, tzinfo=timezone.utc),
    )
    assert error is not None
    assert error.kind == DAILY_KIND
    assert error.retry_at.hour == 0
    assert error.retry_at.day == 20
