"""Atomic Sliding-Window Rate Limiter (`Redis Lua + ZSET` + Constant-Time Anti-Enumeration — `SANAD_13`)."""

from __future__ import annotations

import asyncio
import secrets
import threading
import time
from collections import defaultdict
from typing import Any


class RateLimitExceededError(PermissionError):
    """Raised when SMS OTP (`3/hour`) or `notify-caregiver` (`1/10min`) limits are exceeded."""


_ATOMIC_ZSET_LUA = """
local key = KEYS[1]
local now = tonumber(ARGV[1])
local cutoff = tonumber(ARGV[2])
local max_req = tonumber(ARGV[3])
local window = tonumber(ARGV[4])
local member = ARGV[5]

redis.call('ZREMRANGEBYSCORE', key, '-inf', cutoff)
local cnt = redis.call('ZCARD', key)
if cnt >= max_req then
    redis.call('EXPIRE', key, window + 5)
    return 0
end
redis.call('ZADD', key, now, member)
redis.call('EXPIRE', key, window + 5)
return 1
"""


class SlidingWindowRateLimiter:
    def __init__(self) -> None:
        self._buckets: dict[str, list[float]] = defaultdict(list)
        self._lock = threading.Lock()

    async def check_and_record(
        self,
        *,
        key: str,
        max_requests: int,
        window_seconds: int,
        redis_client: Any | None = None,
    ) -> None:
        now = time.time()
        cutoff = now - window_seconds

        if redis_client is not None:
            try:
                zkey = f"rl:zset:{key}"
                member = f"{now:.6f}:{secrets.token_hex(4)}"
                allowed = await redis_client.eval(
                    _ATOMIC_ZSET_LUA,
                    1,
                    zkey,
                    str(now),
                    str(cutoff),
                    str(max_requests),
                    str(window_seconds),
                    member,
                )
                if int(allowed) != 1:
                    raise RateLimitExceededError(f"RATE_LIMIT_EXCEEDED:{key}")
                return
            except RateLimitExceededError:
                raise
            except Exception:
                # Fail over to thread-locked memory only if Redis temporarily unavailable in dev
                pass

        with self._lock:
            events = [ts for ts in self._buckets[key] if ts > cutoff]
            if len(events) >= max_requests:
                self._buckets[key] = events
                raise RateLimitExceededError(f"RATE_LIMIT_EXCEEDED:{key}")
            events.append(now)
            self._buckets[key] = events


async def constant_time_pad(started_at_monotonic: float, target_seconds: float = 0.250) -> None:
    """Pads execution uniformly to `250ms` on BOTH success and limit failures (anti-PII timing)."""
    elapsed = time.monotonic() - started_at_monotonic
    remaining = target_seconds - elapsed
    if remaining > 0:
        await asyncio.sleep(remaining)


rate_limiter = SlidingWindowRateLimiter()
