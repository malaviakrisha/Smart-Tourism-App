from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from app.core.config import settings
from app.core.redis import upstash_redis_client
from app.api import auth, itinerary # itinerary will be created next

app = FastAPI(
    title=settings.PROJECT_NAME,
    description="Backend microservices for a Zero-Cost Agentic Travel Assistant and Telephony Voice Engine.",
    version="1.0.0"
)

# Set up CORS middleware
# Adjust origins in production as needed
app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.WEB_ORIGINS,
    allow_origin_regex=(r"https?://(?:localhost|127\.0\.0\.1)(?::[0-9]+)?"
                        if settings.ENV == "development" else None),
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

@app.on_event("startup")
def startup_event():
    # Verify/reconnect to Upstash Redis
    upstash_redis_client.connect()

@app.on_event("shutdown")
async def shutdown_event():
    # Close Redis client if open
    if upstash_redis_client.client:
        await upstash_redis_client.client.aclose()
        upstash_redis_client.client = None

@app.get("/")
def read_root():
    return {
        "app": settings.PROJECT_NAME,
        "status": "healthy",
        "documentation": "/docs"
    }

# Register API Routers
app.include_router(auth.router, prefix=f"{settings.API_V1_STR}/auth", tags=["auth"])
app.include_router(itinerary.router, prefix=f"{settings.API_V1_STR}/itinerary", tags=["itinerary"])
