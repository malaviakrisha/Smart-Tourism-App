"""Check failure modes without contacting Firebase, Firestore, Qdrant or AI providers."""
import asyncio
import logging
from unittest.mock import AsyncMock, Mock

import httpx
import pytest
from fastapi.testclient import TestClient

from app.agents import llm_client, travel_graph
from app.core.config import settings
from app.core.security import get_current_user
from app.main import app
from app.services import firestore_wrapper, qdrant_service


@pytest.fixture
def client(monkeypatch):
    monkeypatch.setitem(app.dependency_overrides, get_current_user, lambda: "fixture-user")
    monkeypatch.setattr(settings, "REDIS_URL", "")
    monkeypatch.delenv("SMART_TOURISM_CLOUD_RANKING", raising=False)
    monkeypatch.delenv("SMART_TOURISM_CHECK_AVAILABILITY", raising=False)
    with TestClient(app) as test_client:
        yield test_client


def _kerala(client):
    response = client.post("/api/v1/itinerary/query", json={"destination": "Kerala", "duration_days": 3})
    assert response.status_code == 200
    return response.json()


def test_clean_startup_and_planning_do_not_connect_even_if_keys_exist(client, monkeypatch):
    for key in ["QDRANT_HOST", "GROQ_API_KEY", "GEMINI_API_KEY"]:
        monkeypatch.setattr(settings, key, "fixture")
    remote = Mock(side_effect=AssertionError("No cloud access in default mode"))
    monkeypatch.setattr(qdrant_service, "QdrantClient", remote)
    monkeypatch.setattr(firestore_wrapper.firestore, "Client", remote)
    monkeypatch.setattr(llm_client, "call_groq_api", remote)
    monkeypatch.setattr(llm_client, "call_gemini_api", remote)
    data = _kerala(client)
    assert data["total_cost"] == 2300 and data["is_valid"]
    assert data["availability_verified"] is False
    assert "not confirmed" in data["availability_note"]
    assert "Nothing is booked." in data["availability_note"]
    remote.assert_not_called()


def test_unavailable_and_unknown_slots_are_not_booked(client, monkeypatch):
    monkeypatch.setattr(travel_graph, "check_vendor_slots", lambda slots: dict.fromkeys(slots, False))
    data = _kerala(client)
    assert not data["is_valid"] and data["availability_verified"] is False
    assert "listed as unavailable" in data["availability_note"]
    assert "Nothing is booked." in data["availability_note"]
    assert any("overbooked or closed" in reason for reason in data["validation_errors"])


def test_listed_open_slots_are_not_reservations(client, monkeypatch):
    monkeypatch.setattr(travel_graph, "check_vendor_slots", lambda slots: dict.fromkeys(slots, True))
    data = _kerala(client)
    assert data["is_valid"] and data["availability_verified"] is True
    assert data["availability_note"] == "Listed slots were checked. Nothing is booked."


def test_missing_and_duplicate_vendor_slots_are_read_only(monkeypatch):
    monkeypatch.setenv("SMART_TOURISM_CHECK_AVAILABILITY", "1")
    service = firestore_wrapper.FirestoreWrapper()
    service.db = Mock()
    slot_docs = {time: Mock() for time in ["morning", "afternoon", "evening", "unknown", "invalid"]}
    vendor = service.db.collection.return_value.document.return_value
    vendor.collection.return_value.document.side_effect = slot_docs.__getitem__

    def snapshot(time, active, capacity):
        doc = Mock(exists=True, reference=slot_docs[time])
        doc.to_dict.return_value = {"is_operational": active, "available_slots": capacity}
        return doc

    service.db.get_all.return_value = [
        snapshot("evening", False, 1), snapshot("morning", True, 5),
        Mock(exists=False, reference=slot_docs["afternoon"]),
        snapshot("unknown", None, 4), snapshot("invalid", True, True),
    ]
    times = list(slot_docs) + ["morning"]
    result = service.check_vendor_slots([("Varkala", time) for time in times])
    assert result == {
        ("Varkala", "morning"): True,
        ("Varkala", "afternoon"): None,
        ("Varkala", "evening"): False,
        ("Varkala", "unknown"): None,
        ("Varkala", "invalid"): None,
    }
    service.db.get_all.assert_called_once()
    assert len(service.db.get_all.call_args.args[0]) == 5
    assert service.db.get_all.call_args.kwargs["timeout"] == 2
    for ref in [vendor, *slot_docs.values()]:
        ref.set.assert_not_called()
        ref.create.assert_not_called()
        ref.update.assert_not_called()


def test_failed_slot_stream_is_unverified(monkeypatch):
    monkeypatch.setenv("SMART_TOURISM_CHECK_AVAILABILITY", "1")
    service = firestore_wrapper.FirestoreWrapper()
    service.db = Mock()
    ref = service.db.collection.return_value.document.return_value.collection.return_value.document.return_value
    snapshot = Mock(exists=True, reference=ref)
    snapshot.to_dict.return_value = {"is_operational": True, "available_slots": 1}

    def partial():
        yield snapshot
        raise TimeoutError

    service.db.get_all.return_value = partial()
    slot = ("Kochi", "morning")
    assert service.check_vendor_slots([slot]) == {slot: None}


def test_provider_timeout_falls_back_to_destination_correct_result(client, monkeypatch):
    monkeypatch.setenv("SMART_TOURISM_CLOUD_RANKING", "1")
    monkeypatch.setattr(settings, "GROQ_API_KEY", "demo")
    monkeypatch.setattr(settings, "GEMINI_API_KEY", "fixture")
    monkeypatch.setattr(settings, "QDRANT_HOST", "")
    monkeypatch.setattr(llm_client, "PROVIDER_TIMEOUT", 0.01)

    async def too_slow(*args):
        await asyncio.sleep(1)

    blocked = AsyncMock(side_effect=httpx.HTTPStatusError(
        "limited", request=httpx.Request("POST", "https://example.invalid"),
        response=httpx.Response(429),
    ))
    monkeypatch.setattr(llm_client, "call_groq_api", too_slow)
    monkeypatch.setattr(llm_client, "call_gemini_api", blocked)
    data = _kerala(client)
    assert data["is_valid"] and data["total_cost"] == 2300
    assert {stop["name"] for stop in data["checkpoints"]} == {
        "Varkala Cliff Beach Kerala", "Kovalam Beach Kerala", "Fort Kochi", "Munnar Tea Gardens",
    }
    blocked.assert_awaited_once()


@pytest.mark.asyncio
async def test_failed_provider_does_not_log_credentials(monkeypatch, caplog):
    monkeypatch.setenv("SMART_TOURISM_CLOUD_RANKING", "1")
    monkeypatch.setattr(settings, "GROQ_API_KEY", "not-a-real-secret")
    monkeypatch.setattr(settings, "GEMINI_API_KEY", "also-fixture")
    first = AsyncMock(side_effect=httpx.ReadTimeout("not-a-real-secret"))
    second = AsyncMock(return_value="[0,1]")
    monkeypatch.setattr(llm_client, "call_groq_api", first)
    monkeypatch.setattr(llm_client, "call_gemini_api", second)
    with caplog.at_level(logging.WARNING):
        assert await llm_client.generate_text("fixture", "rank") == "[0,1]"
    assert "not-a-real-secret" not in caplog.text
    second.assert_awaited_once()


def test_optional_vector_deadline_does_not_change_destination(client, monkeypatch):
    vector = Mock(side_effect=TimeoutError("synthetic vector timeout"))
    monkeypatch.setattr(travel_graph, "fetch_spatial_matches", vector)
    data = _kerala(client)
    assert data["is_valid"] and data["total_cost"] == 2300
    assert all(8 <= stop["latitude"] < 13 for stop in data["checkpoints"])
    vector.assert_called_once()
