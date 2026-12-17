"""Session isolation and sign-out. All credentials and stores are local fixtures."""
import time
from unittest.mock import AsyncMock, patch

import jwt
import pytest
from fastapi import HTTPException
from fastapi.testclient import TestClient

from app.core.config import Settings, settings
from app.core.redis import UpstashRedisWrapper, upstash_redis_client
from app.core.security import JWT_COOKIE_NAME, revocation_key
from app.main import app

BASE = "/api/v1/auth"


def _token(uid: str, expiry: int = 600, session: str = "local") -> str:
    now = int(time.time())
    return jwt.encode({
        "sub": uid, "iat": now, "jti": session, "exp": now + expiry,
    }, settings.JWT_SECRET_KEY, algorithm=settings.JWT_ALGORITHM)


@pytest.fixture
def client(monkeypatch):
    monkeypatch.setattr(settings, "ENV", "development")
    monkeypatch.setattr(settings, "REDIS_URL", "")
    monkeypatch.setattr(upstash_redis_client, "client", None)
    monkeypatch.setattr(upstash_redis_client, "_local", {})
    with TestClient(app, base_url="https://local.test") as test_client:
        yield test_client


def bearer(token):
    return {"Authorization": "Bearer " + token}


@pytest.mark.parametrize("source", ["cookie", "bearer", "both"])
def test_sign_out_is_scoped_and_idempotent(client, source):
    alice, bob = _token("a"), _token("b")
    if source != "bearer":
        client.cookies.set(JWT_COOKIE_NAME, alice)
    headers = {} if source == "cookie" else bearer(alice)
    assert client.get(BASE + "/me", headers=headers).json()["user_id"] == "a"
    assert client.post(BASE + "/logout", headers=headers).status_code == 200
    assert client.post(BASE + "/logout", headers=headers).status_code == 200
    assert client.get(BASE + "/me", headers=bearer(alice)).status_code == 401
    assert client.get(BASE + "/me", headers=bearer(bob)).json()["user_id"] == "b"
    assert revocation_key(alice) in upstash_redis_client._local
    assert alice not in str(upstash_redis_client._local)


def test_expired_session_then_new_user(client):
    assert client.get(BASE + "/me", headers=bearer(_token("a", -5))).status_code == 401
    token = _token("a", session="renewed")
    with patch("app.api.auth.verify_firebase_and_issue_cookie", AsyncMock(return_value=token)):
        result = client.post(BASE + "/login", json={"firebase_token": "local-fixture"})
    assert result.json()["token"] == token
    assert result.headers["cache-control"] == "no-store"
    assert client.get(BASE + "/me").json()["user_id"] == "a"
    assert client.get(BASE + "/me", headers=bearer(_token("b"))).json()["user_id"] == "b"
    assert client.post(BASE + "/logout").status_code == 200
    assert client.get(BASE + "/me").status_code == 401


def test_shared_store_outage_is_not_a_silent_downgrade(client, monkeypatch):
    unavailable = AsyncMock()
    unavailable.get.side_effect = ConnectionError()
    unavailable.setex.side_effect = ConnectionError()
    monkeypatch.setattr(upstash_redis_client, "client", unavailable)
    token = _token("a")
    assert client.get(BASE + "/me", headers=bearer(token)).status_code == 503
    assert client.post(BASE + "/logout", headers=bearer(token)).status_code == 503
    assert not upstash_redis_client._local
    monkeypatch.setattr(upstash_redis_client, "client", None)


@pytest.mark.asyncio
async def test_development_store_expires(monkeypatch):
    store = UpstashRedisWrapper()
    monkeypatch.setattr(settings, "REDIS_URL", "")
    monkeypatch.setattr(settings, "ENV", "development")
    with patch("app.core.redis.time.monotonic", return_value=50):
        await store.setex("session", 10, "revoked")
        assert await store.get("session") == "revoked"
    with patch("app.core.redis.time.monotonic", return_value=60):
        assert await store.get("session") is None
    monkeypatch.setattr(settings, "ENV", "production")
    with pytest.raises(HTTPException) as exc:
        await store.get("missing")
    assert exc.value.status_code == 503


def test_production_settings_require_secure_session_storage(monkeypatch):
    monkeypatch.setenv("ENV", "production")
    monkeypatch.setenv("JWT_SECRET_KEY", "BACKEND_JWT_SECRET_KEY_0")
    monkeypatch.delenv("REDIS_URL", raising=False)
    monkeypatch.delenv("WEB_ORIGINS", raising=False)
    with pytest.raises(ValueError, match="JWT_SECRET_KEY"):
        Settings()
    monkeypatch.setenv("JWT_SECRET_KEY", "local-only-test-key" * 3)
    with pytest.raises(ValueError, match="REDIS_URL"):
        Settings()
    monkeypatch.setenv("REDIS_URL", "redis://127.0.0.1")
    monkeypatch.delenv("FIREBASE_PROJECT_ID", raising=False)
    assert Settings().FIREBASE_PROJECT_ID == "smarttourism-5e508"
    monkeypatch.setenv("WEB_ORIGINS", "*")
    with pytest.raises(ValueError, match="explicit web origins"):
        Settings()
