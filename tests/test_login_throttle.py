"""Unit tests for console_throttle (pure, no streamlit / no DB).

Time is injected via the `now=` parameter everywhere, so these are deterministic.
"""
import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).parent.parent))

from console_throttle import Throttle, minutos  # noqa: E402


def make(**kw):
    defaults = dict(max_attempts=5, window_s=900, lockout_s=900, global_max=30)
    defaults.update(kw)
    return Throttle(**defaults)


def test_allows_under_threshold():
    t = make()
    for i in range(4):
        assert t.retry_after("a@x.mx", now=i) == 0.0
        t.record("a@x.mx", now=i)
    assert t.retry_after("a@x.mx", now=10) == 0.0


def test_locks_on_fifth_failure_within_window():
    t = make()
    for i in range(5):
        t.record("a@x.mx", now=float(i))
    wait = t.retry_after("a@x.mx", now=5.0)
    assert wait > 0
    assert wait == 900.0 - 1.0  # locked at t=4 for 900s, asked at t=5


def test_old_failures_fall_out_of_window():
    t = make()
    for i in range(4):
        t.record("a@x.mx", now=float(i))
    # 5th failure arrives after the window emptied → no lock
    t.record("a@x.mx", now=2000.0)
    assert t.retry_after("a@x.mx", now=2000.0) == 0.0


def test_lock_expires_and_resets():
    t = make()
    for i in range(5):
        t.record("a@x.mx", now=float(i))
    assert t.retry_after("a@x.mx", now=100.0) > 0
    # after the lockout passes, the identity starts fresh
    assert t.retry_after("a@x.mx", now=4 + 901.0) == 0.0
    t.record("a@x.mx", now=4 + 902.0)
    assert t.retry_after("a@x.mx", now=4 + 902.0) == 0.0


def test_success_clears_identity():
    t = make()
    for i in range(4):
        t.record("a@x.mx", now=float(i))
    t.clear("a@x.mx")
    t.record("a@x.mx", now=5.0)   # would have been the 5th → lock
    assert t.retry_after("a@x.mx", now=5.0) == 0.0


def test_identity_is_normalized():
    t = make()
    for i in range(5):
        t.record("  A@X.mx ", now=float(i))
    assert t.retry_after("a@x.mx", now=5.0) > 0


def test_global_budget_blocks_identity_rotation():
    t = make(global_max=10)
    for i in range(10):
        t.record(f"user{i}@x.mx", now=float(i))
    # a brand-new identity is also locked out
    assert t.retry_after("fresh@x.mx", now=10.0) > 0


def test_locked_identity_does_not_block_others():
    t = make()
    for i in range(5):
        t.record("a@x.mx", now=float(i))
    assert t.retry_after("a@x.mx", now=5.0) > 0
    assert t.retry_after("b@x.mx", now=5.0) == 0.0


def test_recovery_profile_three_sends():
    t = make(max_attempts=3, global_max=15)
    t.record("a@x.mx", now=0.0)
    t.record("a@x.mx", now=1.0)
    assert t.retry_after("a@x.mx", now=2.0) == 0.0
    t.record("a@x.mx", now=2.0)
    assert t.retry_after("a@x.mx", now=3.0) > 0


def test_minutos_ceils_and_floors_at_one():
    assert minutos(1) == 1
    assert minutos(60) == 1
    assert minutos(61) == 2
    assert minutos(899) == 15
