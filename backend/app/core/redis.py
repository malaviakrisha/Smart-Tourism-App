"""Single-process revocation store in development, shared Redis when configured."""
import time

import redis.asyncio as aioredis
from fastapi import HTTPException

from app.core.config import settings


class UpstashRedisWrapper:
    def __init__(self):
        self.client = None
        self._local: dict[str, tuple[float, str]] = {}

    def connect(self):
        if settings.REDIS_URL and self.client is None:
            self.client = aioredis.from_url(
                settings.REDIS_URL, decode_responses=True,
                socket_timeout=3, socket_connect_timeout=3,
            )

    def _require_local(self):
        if settings.REDIS_URL or settings.ENV == "production":
            raise HTTPException(503, "Session store unavailable. Please retry.")

    async def setex(self, key: str, seconds: int, value: str):
        if self.client is not None:
            try:
                if not await self.client.setex(key, seconds, value):
                    raise RuntimeError("Revocation not acknowledged")
                return
            except Exception as exc:
                raise HTTPException(503, "Could not revoke session. Please retry.") from exc
        self._require_local()
        now = time.monotonic()
        self._local = {k: v for k, v in self._local.items() if v[0] > now}
        self._local[key] = (now + seconds, value)

    async def get(self, key: str) -> str | None:
        if self.client is not None:
            try:
                return await self.client.get(key)
            except Exception as exc:
                # Never silently downgrade to an empty per-worker blacklist.
                raise HTTPException(503, "Session store unavailable. Please retry.") from exc
        self._require_local()
        entry = self._local.get(key)
        if entry and entry[0] > time.monotonic():
            return entry[1]
        self._local.pop(key, None)
        return None


upstash_redis_client = UpstashRedisWrapper()
