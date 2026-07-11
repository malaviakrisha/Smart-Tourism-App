from fastapi import Request, HTTPException, Security, status
from fastapi.security import APIKeyCookie
import jwt
import httpx
import logging
from datetime import datetime, timedelta, timezone
from app.core.config import settings
from app.core.redis import upstash_redis_client

logger = logging.getLogger("app.core.security")

JWT_COOKIE_NAME = "secure_access_token"
cookie_sec = APIKeyCookie(name=JWT_COOKIE_NAME, auto_error=False)

async def verify_firebase_and_issue_cookie(firebase_token: str) -> str:
    """Validates incoming Firebase token and signs a secure, backend-controlled JWT."""
    async with httpx.AsyncClient() as client:
        # Query Google's public certificates to verify token authenticity
        certs_url = "https://www.googleapis.com/robot/v1/metadata/x509/securetoken@system.gserviceaccount.com"
        try:
            response = await client.get(certs_url)
            public_certs = response.json()
        except Exception as e:
            logger.error(f"Failed to fetch Google public certs: {e}")
            raise HTTPException(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                detail="Authentication provider service unavailable."
            )
     
    try:
        # Decode and verify the signature using the retrieved certificate keys
        header = jwt.get_unverified_header(firebase_token)
        kid = header.get("kid")
        if not kid or kid not in public_certs:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED, 
                detail="Invalid token identity key."
            )
         
        # Google Firebase ID tokens use RS256 algorithm
        from cryptography.x509 import load_pem_x509_certificate
        cert_str = public_certs[kid]
        cert_obj = load_pem_x509_certificate(cert_str.encode("utf-8"))
        public_key = cert_obj.public_key()
        
        decoded = jwt.decode(
            firebase_token,  
            public_key,  
            algorithms=["RS256"],  
            audience=settings.FIREBASE_PROJECT_ID,
            leeway=120
        )
    except jwt.PyJWTError as e:
        logger.warning(f"Firebase token validation failed: {e}")
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED, 
            detail=f"Signature validation failed: {str(e)}"
        )
         
    # Generate custom server-signed JWT access token
    expire = datetime.now(timezone.utc) + timedelta(hours=settings.ACCESS_TOKEN_EXPIRE_HOURS)
    server_payload = {
        "sub": decoded["sub"],
        "email": decoded.get("email"),
        "exp": int(expire.timestamp())
    }
    encoded_jwt = jwt.encode(server_payload, settings.JWT_SECRET_KEY, algorithm=settings.JWT_ALGORITHM)
    return encoded_jwt

async def invalidate_jwt_session(token: str, expiration_epoch: int):
    """Adds the token's signature to the Upstash Redis blacklist database."""
    current_time = int(datetime.now(timezone.utc).timestamp())
    remaining_ttl = expiration_epoch - current_time
    if remaining_ttl > 0:
        # Store key with auto-expiry corresponding to remaining life
        await upstash_redis_client.setex(f"blacklist:{token}", remaining_ttl, "revoked")

async def get_current_user(request: Request) -> str:
    """Dependency to check and retrieve the current authenticated user ID from secure cookies."""
    token = request.cookies.get(JWT_COOKIE_NAME)
    if not token:
        # Check Authorization header as fallback if cookies aren't used (useful for web sockets and API tests)
        auth_header = request.headers.get("Authorization")
        if auth_header and auth_header.startswith("Bearer "):
            token = auth_header.split(" ")[1]
            
    if not token:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Missing access token."
        )
        
    # Check blacklist in Redis
    is_revoked = await upstash_redis_client.get(f"blacklist:{token}")
    if is_revoked:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Session has been logged out/revoked."
        )
        
    try:
        payload = jwt.decode(
            token,
            settings.JWT_SECRET_KEY,
            algorithms=[settings.JWT_ALGORITHM]
        )
        user_id: str = payload.get("sub")
        if user_id is None:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Invalid token payload."
            )
        return user_id
    except jwt.ExpiredSignatureError:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Token signature has expired."
        )
    except jwt.PyJWTError:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Could not validate credentials."
        )
