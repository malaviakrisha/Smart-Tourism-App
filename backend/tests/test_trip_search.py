from collections import Counter

import pytest
from fastapi.testclient import TestClient

from app.agents import travel_graph
from app.core.security import get_current_user
from app.main import app
from app.services.catalogue import TOURISM_DATA
from app.services.catalogue_search import destination_index, match_destination

ROUTE = "/api/v1/itinerary/query"


@pytest.fixture
def client(monkeypatch):
    monkeypatch.setitem(app.dependency_overrides, get_current_user, lambda: "local-roadmap-review")
    monkeypatch.setattr(travel_graph, "check_vendor_slots", lambda slots: dict.fromkeys(slots, None))
    with TestClient(app) as client:
        yield client


def plan(client, destination, days=3, budget="budget", interests=None):
    response = client.post(ROUTE, json={
        "destination": destination, "duration_days": days, "budget_tier": budget,
        "interests": interests or [],
    })
    assert response.status_code == 200
    return response.json()


def test_offline_suggestions_derive_from_the_48_places_and_always_resolve():
    assert len(TOURISM_DATA) == 48
    assert ("Munnar", "Kerala") in destination_index()
    assert ("Kerala", "Kerala") in destination_index()
    for name, region in destination_index():
        query = name if name == region else f"{name}, {region}"
        assert {item["region"] for item in match_destination(query)} == {region}, query


def test_original_kerala_plan_has_explicit_days_in_order(client):
    data = plan(client, "  Kerala, INDIA  ")
    assert data["region"] == "Kerala"
    checkpoints = data["checkpoints"]
    assert data["total_cost"] == 2300 and data["is_valid"]
    assert [item["day_number"] for item in checkpoints] == [1, 1, 2, 3]
    assert [item["time_slot"] for item in checkpoints] == [
        "09:00 - 11:00", "14:00 - 16:00", "09:00 - 11:00", "09:00 - 11:00",
    ]
    assert not data["availability_verified"]


def test_prefer_interest_without_leaving_region_or_exceeding_budget(client):
    base = plan(client, "Kerala", days=1)
    interest = plan(client, "Kerala", days=1, interests=["nature"])
    by_name = {place["name"]: place for place in match_destination("Kerala")}
    assert base["checkpoints"] != interest["checkpoints"]
    assert by_name[interest["checkpoints"][0]["name"]]["category"] == "nature"
    assert interest["total_cost"] <= 3000
    assert Counter(item["day_number"] for item in interest["checkpoints"]) == {1: 2}


def test_partial_and_no_match_never_call_unrelated_places_valid(client):
    too_long = plan(client, "Munnar, Kerala", days=14)
    assert not too_long["is_valid"] and too_long["validation_errors"]
    assert [item["name"] for item in too_long["checkpoints"]] == ["Munnar Tea Gardens"]
    assert too_long["region"] == "Kerala"
    unknown = plan(client, "City outside catalogue")
    assert unknown["region"] is None
    assert not unknown["is_valid"] and not unknown["checkpoints"]


def test_invalid_interest_rejected(client):
    response = client.post(ROUTE, json={
        "destination": "Kerala", "duration_days": 3, "interests": ["not-a-category"],
    })
    assert response.status_code == 422
