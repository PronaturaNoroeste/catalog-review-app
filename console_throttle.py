"""In-memory rate limiting for the console login gate (no streamlit imports —
unit-testable, see tests/test_login_throttle.py).

The store is a module-level dict guarded by a threading.Lock: Streamlit serves
every browser session from one process, so this throttles across *all* sessions.
State resets on container restart — acceptable for an internal tool (a restart
just re-opens the 5-attempt budget, it doesn't leak anything).
"""
from __future__ import annotations

import threading
import time
from collections import deque


def _norm(identity: str) -> str:
    return (identity or "").strip().lower()


class Throttle:
    """Sliding-window attempt limiter with a hard lockout.

    - `record(identity)` logs one attempt (a failed login, or one recovery e-mail).
    - When an identity accumulates `max_attempts` within `window_s`, it locks for
      `lockout_s`; `retry_after(identity)` then returns the seconds remaining.
    - A separate global budget (`global_max` within the same window) caps the
      whole server, so rotating identities doesn't bypass the limit.
    - `clear(identity)` forgets the identity (call it on successful login).
    """

    _GLOBAL = "__global__"

    def __init__(self, max_attempts: int = 5, window_s: float = 900.0,
                 lockout_s: float = 900.0, global_max: int = 30):
        self.max_attempts = max_attempts
        self.window_s = window_s
        self.lockout_s = lockout_s
        self.global_max = global_max
        self._lock = threading.Lock()
        self._events: dict[str, deque[float]] = {}
        self._locked_until: dict[str, float] = {}

    # -- internals ---------------------------------------------------------
    def _prune(self, key: str, now: float) -> deque[float]:
        q = self._events.setdefault(key, deque())
        while q and now - q[0] > self.window_s:
            q.popleft()
        return q

    def _retry_after_key(self, key: str, now: float) -> float:
        until = self._locked_until.get(key, 0.0)
        if until > now:
            return until - now
        if until:  # lock expired → fresh start for this key
            self._locked_until.pop(key, None)
            self._events.pop(key, None)
        return 0.0

    # -- API ----------------------------------------------------------------
    def retry_after(self, identity: str, now: float | None = None) -> float:
        """Seconds the caller must wait (0.0 = allowed to try)."""
        now = time.monotonic() if now is None else now
        with self._lock:
            return max(self._retry_after_key(_norm(identity), now),
                       self._retry_after_key(self._GLOBAL, now))

    def record(self, identity: str, now: float | None = None) -> None:
        """Log one attempt; sets the lock when a budget is exhausted."""
        now = time.monotonic() if now is None else now
        with self._lock:
            for key, limit in ((_norm(identity), self.max_attempts),
                               (self._GLOBAL, self.global_max)):
                q = self._prune(key, now)
                q.append(now)
                if len(q) >= limit:
                    self._locked_until[key] = now + self.lockout_s

    def clear(self, identity: str) -> None:
        with self._lock:
            key = _norm(identity)
            self._events.pop(key, None)
            self._locked_until.pop(key, None)


# Shared instances (process-wide). Login: 5 fails / 15 min → 15 min lock.
LOGIN_THROTTLE = Throttle(max_attempts=5, window_s=900, lockout_s=900, global_max=30)
# Recovery e-mails: every send counts, 3 / 15 min per address (anti e-mail-spam).
RECOVER_THROTTLE = Throttle(max_attempts=3, window_s=900, lockout_s=900, global_max=15)


def minutos(seconds: float) -> int:
    """Ceil-to-minutes for user-facing Spanish messages (at least 1)."""
    return max(1, int((seconds + 59) // 60))
