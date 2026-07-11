import logging
import redis.asyncio as aioredis
from app.core.config import settings

logger = logging.getLogger("app.core.redis")

class UpstashRedisWrapper:
    def __init__(self):
        self.client = None
        self._mock_db = {} # Local in-memory fallback for local development without credentials

    def connect(self):
        if settings.REDIS_URL:
            try:
                # Upstash Redis URLs use rediss:// standard
                self.client = aioredis.from_url(
                    settings.REDIS_URL,
                    decode_responses=True,
                    socket_timeout=5.0,
                    retry_on_timeout=True
                )
                logger.info("Connected to Upstash Redis database.")
            except Exception as e:
                logger.error(f"Failed to connect to Upstash Redis: {e}. Falling back to in-memory store.")
                self.client = None
        else:
            logger.warning("REDIS_URL is not set. Using local in-memory store for session invalidation.")

    async def setex(self, key: str, seconds: int, value: str):
        if self.client:
            try:
                await self.client.setex(key, seconds, value)
            except Exception as e:
                logger.error(f"Redis setex error: {e}. Falling back to local store.")
                self._mock_db[key] = value
        else:
            self._mock_db[key] = value

    async def get(self, key: str) -> str | None:
        if self.client:
            try:
                return await self.client.get(key)
            except Exception as e:
                logger.error(f"Redis get error: {e}. Falling back to local store.")
                return self._mock_db.get(key)
        else:
            return self._mock_db.get(key)

upstash_redis_client = UpstashRedisWrapper()
# Connect on module import or call connect() in startup event handler
upstash_redis_client.connect()
