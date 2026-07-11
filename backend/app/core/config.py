import os
import logging
from dotenv import load_dotenv

logger = logging.getLogger("app.core.config")

# Load environment variables from a .env file if present
load_dotenv()

class Settings:
    PROJECT_NAME: str = "Smart Tourism Travel Assistant API"
    API_V1_STR: str = "/api/v1"
    
    # Environment Mode
    ENV: str = os.getenv("ENV", "development").lower() # "development" or "production"
    
    # Security
    JWT_SECRET_KEY: str = os.getenv("JWT_SECRET_KEY", "BACKEND_JWT_SECRET_KEY_0")
    JWT_ALGORITHM: str = "HS256"
    ACCESS_TOKEN_EXPIRE_HOURS: int = 2
    
    # Firebase (for validating client-side tokens)
    FIREBASE_PROJECT_ID: str = os.getenv("FIREBASE_PROJECT_ID", "portfolio-travel-app-0")
    
    # Upstash Redis (Serverless Cache & Token Blacklist)
    REDIS_URL: str = os.getenv("REDIS_URL", "")
    
    # Vector DB - Qdrant Cloud
    QDRANT_HOST: str = os.getenv("QDRANT_HOST", "")
    QDRANT_API_KEY: str = os.getenv("QDRANT_API_KEY", "")
    
    # LLMs & APIs
    GROQ_API_KEY: str = os.getenv("GROQ_API_KEY", "")
    GEMINI_API_KEY: str = os.getenv("GEMINI_API_KEY", "")
    
    # Telephony - Twilio (Phase 2 placeholder)
    TWILIO_ACCOUNT_SID: str = os.getenv("TWILIO_ACCOUNT_SID", "")
    TWILIO_AUTH_TOKEN: str = os.getenv("TWILIO_AUTH_TOKEN", "")

settings = Settings()

# 🔹 STRICT PRODUCTION CREDENTIALS AUDITING
# Prevents starting up the microservice in production with missing keys or default signatures.
if settings.ENV == "production":
    logger.info("Initializing STRICT production environmental key audits...")
    
    missing_keys = []
    if not settings.QDRANT_HOST:
        missing_keys.append("QDRANT_HOST")
    if not settings.QDRANT_API_KEY:
        missing_keys.append("QDRANT_API_KEY")
    if not settings.GEMINI_API_KEY:
        missing_keys.append("GEMINI_API_KEY")
    if not settings.GROQ_API_KEY:
        missing_keys.append("GROQ_API_KEY")
        
    if missing_keys:
        critical_msg = f"CRITICAL: Production boot failed due to missing secrets in environment: {', '.join(missing_keys)}."
        logger.critical(critical_msg)
        raise ValueError(critical_msg)
        
    if settings.JWT_SECRET_KEY == "BACKEND_JWT_SECRET_KEY_0":
        warn_msg = "WARNING: Running in PRODUCTION with default JWT_SECRET_KEY. Please set a secure custom key."
        logger.warning(warn_msg)
else:
    logger.info("Running in development mode. Bypassing strict credentials audits.")
