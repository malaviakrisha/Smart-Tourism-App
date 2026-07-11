from fastapi import APIRouter, Response, Request, HTTPException, status, Depends
from pydantic import BaseModel
import jwt
import logging
from app.core.config import settings
from app.core.security import (
    verify_firebase_and_issue_cookie, 
    invalidate_jwt_session,
    JWT_COOKIE_NAME,
    get_current_user
)

router = APIRouter()
logger = logging.getLogger("app.api.auth")

class LoginRequest(BaseModel):
    firebase_token: str

@router.post("/login")
async def login(payload: LoginRequest, response: Response):
    """Exchanges a client Firebase ID token for a secure backend JWT cookie."""
    try:
        encoded_jwt = await verify_firebase_and_issue_cookie(payload.firebase_token)
        
        # Set the token in an HttpOnly, Secure, SameSite=Strict cookie
        response.set_cookie(
            key=JWT_COOKIE_NAME,
            value=encoded_jwt,
            httponly=True,
            secure=True,  # Set to True for HTTPS. Most clients testing locally (over HTTPS or localhost) support this.
            samesite="strict",
            max_age=settings.ACCESS_TOKEN_EXPIRE_HOURS * 3600
        )
        return {
            "status": "success", 
            "message": "Authenticated successfully.",
            "token": encoded_jwt
        }
    except HTTPException as he:
        raise he
    except Exception as e:
        logger.error(f"Unexpected login error: {e}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="An error occurred during authentication."
        )

@router.post("/logout")
async def logout(request: Request, response: Response):
    """Logs out the current session and blacklists the active JWT token."""
    token = request.cookies.get(JWT_COOKIE_NAME)
    if token:
        try:
            # Decode token without verification of expiration to get remaining time
            payload = jwt.decode(
                token,
                settings.JWT_SECRET_KEY,
                algorithms=[settings.JWT_ALGORITHM],
                options={"verify_exp": True} # Still check expiration so we don't blacklist already expired tokens
            )
            exp = payload.get("exp")
            if exp:
                await invalidate_jwt_session(token, exp)
        except jwt.ExpiredSignatureError:
            # Token is already expired, no need to blacklist
            pass
        except jwt.PyJWTError:
            pass

    # Clear cookie
    response.delete_cookie(
        key=JWT_COOKIE_NAME,
        httponly=True,
        secure=True,
        samesite="strict"
    )
    return {"status": "success", "message": "Logged out successfully."}

@router.get("/me")
async def test_auth(user_id: str = Depends(get_current_user)):
    """Simple test route to verify token validity."""
    return {"status": "authenticated", "user_id": user_id}
