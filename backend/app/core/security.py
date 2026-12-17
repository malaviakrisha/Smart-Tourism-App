"""Validate Firebase identities and issue short-lived, individually revocable sessions."""
import hashlib
import secrets
from datetime import datetime, timedelta, timezone

import httpx
import jwt
from cryptography.x509 import load_pem_x509_certificate
from fastapi import HTTPException, Request

from app.core.config import settings
from app.core.redis import upstash_redis_client

JWT_COOKIE_NAME = "secure_access_token"
_CERTS_URL = "https://www.googleapis.com/robot/v1/metadata/x509/securetoken@system.gserviceaccount.com"


async def verify_firebase_and_issue_cookie(firebase_token: str) -> str:
    try:
        header = jwt.get_unverified_header(firebase_token)
        kid = header.get("kid")
        if not isinstance(kid, str) or not kid or header.get("alg") != "RS256":
            raise jwt.InvalidTokenError()
    except jwt.PyJWTError as exc:
        raise HTTPException(401, "Invalid sign-in token.") from exc

    try:
        async with httpx.AsyncClient(timeout=5.0) as client:
            response = await client.get(_CERTS_URL)
            response.raise_for_status()
            certs = response.json()
        if not isinstance(certs, dict) or not certs:
            raise ValueError("Missing provider certificates")
        if kid not in certs:
            raise HTTPException(401, "Please sign in again.")
        public_key = load_pem_x509_certificate(certs[kid].encode()).public_key()
    except (httpx.HTTPError, ValueError, TypeError, AttributeError) as exc:
        raise HTTPException(503, "Sign-in provider unavailable. Please retry.") from exc

    try:
        decoded = jwt.decode(
            firebase_token, public_key, algorithms=["RS256"],
            audience=settings.FIREBASE_PROJECT_ID,
            issuer=f"https://securetoken.google.com/{settings.FIREBASE_PROJECT_ID}",
            options={"require": ["sub", "exp", "iat", "auth_time"]},
        )
        uid = decoded["sub"]
        if (not isinstance(uid, str) or not 1 <= len(uid) <= 128
                or not isinstance(decoded["auth_time"], int)
                or decoded["auth_time"] > datetime.now(timezone.utc).timestamp()):
            raise jwt.InvalidTokenError()
    except (jwt.PyJWTError, ValueError, TypeError) as exc:
        raise HTTPException(401, "Please sign in again.") from exc

    now = datetime.now(timezone.utc)
    return jwt.encode({
        "sub": uid, "jti": secrets.token_urlsafe(24), "iat": now,
        "exp": now + timedelta(hours=settings.ACCESS_TOKEN_EXPIRE_HOURS),
    }, settings.JWT_SECRET_KEY, algorithm=settings.JWT_ALGORITHM)


def session_token(request: Request) -> str | None:
    """An explicit mobile session wins over an older browser cookie."""
    auth = request.headers.get("Authorization")
    if auth is not None:
        scheme, _, token = auth.partition(" ")
        if scheme.lower() != "bearer" or not token.strip():
            raise HTTPException(401, "Supply a valid bearer session.")
        return token.strip()
    return request.cookies.get(JWT_COOKIE_NAME)


def decode_session(token: str) -> dict:
    payload = jwt.decode(
        token, settings.JWT_SECRET_KEY, algorithms=[settings.JWT_ALGORITHM],
        options={"require": ["exp", "sub", "jti", "iat"]},
    )
    if not isinstance(payload["sub"], str) or not payload["sub"]:
        raise jwt.InvalidTokenError()
    return payload


def revocation_key(token: str) -> str:
    # Do not send reusable credentials to the session store.
    return "blacklist:" + hashlib.sha256(token.encode()).hexdigest()


async def invalidate_jwt_session(token: str, expiration_epoch: int):
    ttl = int(expiration_epoch) - int(datetime.now(timezone.utc).timestamp())
    if ttl > 0:
        await upstash_redis_client.setex(revocation_key(token), ttl, "revoked")


async def get_current_user(request: Request) -> str:
    token = session_token(request)
    if not token:
        raise HTTPException(401, "Missing access token.")
    try:
        payload = decode_session(token)
    except (jwt.PyJWTError, ValueError, TypeError) as exc:
        raise HTTPException(401, "Invalid or expired session.") from exc
    if await upstash_redis_client.get(revocation_key(token)):
        raise HTTPException(401, "Session has been signed out.")
    return payload["sub"]
