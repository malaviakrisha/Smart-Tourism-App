"""Local development works without paid providers or long-lived default keys."""
import os
import secrets

from dotenv import load_dotenv

load_dotenv()


class Settings:
    PROJECT_NAME = "Smart Tourism Travel Assistant API"
    API_V1_STR = "/api/v1"
    JWT_ALGORITHM = "HS256"
    ACCESS_TOKEN_EXPIRE_HOURS = 2

    def __init__(self):
        self.ENV = os.getenv("ENV", "development").strip().lower()
        if self.ENV not in ("development", "production"):
            raise ValueError("ENV must be development or production.")

        self.FIREBASE_PROJECT_ID = os.getenv("FIREBASE_PROJECT_ID", "smarttourism-5e508").strip()
        self.REDIS_URL = os.getenv("REDIS_URL", "").strip()
        key = os.getenv("JWT_SECRET_KEY", "").strip()
        if not self.FIREBASE_PROJECT_ID:
            raise ValueError("Set FIREBASE_PROJECT_ID to the project used by this app.")
        if self.ENV == "production":
            if len(key.encode()) < 32 or key == "BACKEND_JWT_SECRET_KEY_0":
                raise ValueError("Set JWT_SECRET_KEY to a random value of at least 32 bytes.")
            if not self.REDIS_URL:
                raise ValueError("Set REDIS_URL for shared session revocation in production.")
        # A local server restart also discards its process-local revocations.
        # Use an ephemeral key in that case, so old sessions cannot come back.
        self.JWT_SECRET_KEY = key if key and self.REDIS_URL else secrets.token_urlsafe(48)

        self.WEB_ORIGINS = [
            origin.strip() for origin in os.getenv("WEB_ORIGINS", "").split(",") if origin.strip()
        ]
        if any(origin == "*" or (self.ENV == "production" and not origin.startswith("https://"))
               for origin in self.WEB_ORIGINS):
            raise ValueError("Use explicit web origins (HTTPS in production).")

        # Optional ranking integrations. The local catalogue does not require them.
        self.QDRANT_HOST = os.getenv("QDRANT_HOST", "")
        self.QDRANT_API_KEY = os.getenv("QDRANT_API_KEY", "")
        self.GROQ_API_KEY = os.getenv("GROQ_API_KEY", "")
        self.GEMINI_API_KEY = os.getenv("GEMINI_API_KEY", "")
        self.TWILIO_ACCOUNT_SID = os.getenv("TWILIO_ACCOUNT_SID", "")
        self.TWILIO_AUTH_TOKEN = os.getenv("TWILIO_AUTH_TOKEN", "")


settings = Settings()
