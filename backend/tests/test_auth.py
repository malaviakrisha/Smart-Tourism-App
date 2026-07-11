import os
import sys
import pytest
from datetime import datetime, timezone

# Add parent directory to sys.path
current_dir = os.path.dirname(os.path.abspath(__file__))
parent_dir = os.path.dirname(current_dir)
sys.path.append(parent_dir)

import jwt
from app.core.config import settings
from app.core.security import verify_firebase_and_issue_cookie, invalidate_jwt_session

def test_jwt_encoding_decoding():
    """Tests if our backend-controlled JWT encoding and decoding works with standard configurations."""
    payload = {
        "sub": "user_12345",
        "email": "test@example.com",
        "exp": int(datetime.now(timezone.utc).timestamp()) + 3600
    }
    
    encoded = jwt.encode(payload, settings.JWT_SECRET_KEY, algorithm=settings.JWT_ALGORITHM)
    assert encoded is not None
    
    decoded = jwt.decode(encoded, settings.JWT_SECRET_KEY, algorithms=[settings.JWT_ALGORITHM])
    assert decoded["sub"] == "user_12345"
    assert decoded["email"] == "test@example.com"

@pytest.mark.asyncio
async def test_session_invalidation():
    """Verifies blacklist logic adds tokens to Upstash Redis wrapper blacklist successfully."""
    from app.core.redis import upstash_redis_client
    
    test_token = "mock_token_signature_xyz"
    expiry = int(datetime.now(timezone.utc).timestamp()) + 10
    
    # Invalidate session
    await invalidate_jwt_session(test_token, expiry)
    
    # Retrieve from client
    blacklisted = await upstash_redis_client.get(f"blacklist:{test_token}")
    assert blacklisted == "revoked"
