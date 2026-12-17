import jwt
from fastapi import APIRouter, Depends, Request, Response
from pydantic import BaseModel, Field

from app.core.config import settings
from app.core.security import (
    JWT_COOKIE_NAME, decode_session, get_current_user, invalidate_jwt_session,
    session_token, verify_firebase_and_issue_cookie,
)

router = APIRouter()


class LoginRequest(BaseModel):
    firebase_token: str = Field(min_length=1, max_length=16384)


@router.post("/login")
async def login(payload: LoginRequest, response: Response):
    token = await verify_firebase_and_issue_cookie(payload.firebase_token)
    response.headers["Cache-Control"] = "no-store"
    response.set_cookie(
        key=JWT_COOKIE_NAME, value=token, httponly=True, secure=True,
        samesite="strict", max_age=settings.ACCESS_TOKEN_EXPIRE_HOURS * 3600,
    )
    return {"status": "success", "message": "Authenticated successfully.", "token": token}


@router.post("/logout")
async def logout(request: Request, response: Response):
    # Revoke both credentials if a browser has a different stale cookie.
    for token in {session_token(request), request.cookies.get(JWT_COOKIE_NAME)}:
        if token:
            try:
                claims = decode_session(token)
            except (jwt.PyJWTError, ValueError, TypeError):
                # Signing out an expired/invalid session remains idempotent.
                continue
            await invalidate_jwt_session(token, claims["exp"])
    response.delete_cookie(
        key=JWT_COOKIE_NAME, httponly=True, secure=True, samesite="strict",
    )
    return {"status": "success", "message": "Logged out successfully."}


@router.get("/me")
async def test_auth(user_id: str = Depends(get_current_user)):
    return {"status": "authenticated", "user_id": user_id}
