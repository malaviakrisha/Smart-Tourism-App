"""Destination regressions using synthetic users and the fixed local catalogue."""

from unittest.mock import AsyncMock, Mock

import pytest
from fastapi.testclient import TestClient

from app.agents import travel_graph
from app.core.config import settings
from app.core.security import get_current_user
from app.main import app
from app.services.catalogue import TOURISM_DATA
from app.services.qdrant_service import CataloguePoint, qdrant_service

PATH = "/api/v1/itinerary/query"


@pytest.fixture
def planner(monkeypatch):
    monkeypatch.setattr(settings, "GROQ_API_KEY", "")
    monkeypatch.setattr(settings, "GEMINI_API_KEY", "")
    monkeypatch.setattr(qdrant_service, "client", None)
    monkeypatch.setattr(travel_graph, "check_vendor_slots", lambda slots: dict.fromkeys(slots, True))
    monkeypatch.setitem(app.dependency_overrides, get_current_user, lambda: "local-fixture")
    with TestClient(app) as client:
        yield client


def plan(client, destination, days=3, tier="budget"):
    response = client.post(PATH, json={
        "destination": destination, "duration_days": days, "budget_tier": tier,
    })
    assert response.status_code == 200
    return response.json()


@pytest.mark.parametrize("destination", ["Kerala", " kErAlA  ", "Kerala, India", "Kerala   India"])
def test_kerala_never_falls_back_to_uttarakhand(planner, destination):
    data = plan(planner, destination)
    assert data["catalogue_version"] == "fixed-48-v1"
    assert data["is_valid"] and not data["validation_errors"]
    assert data["total_cost"] == 2300
    assert [p["name"] for p in data["checkpoints"]] == [
        "Varkala Cliff Beach Kerala", "Kovalam Beach Kerala", "Fort Kochi", "Munnar Tea Gardens",
    ]
    kerala = {item["name"]: item for item in TOURISM_DATA if item["region"] == "Kerala"}
    for stop in data["checkpoints"]:
        place = kerala[stop["name"]]
        assert (stop["latitude"], stop["longitude"]) == (place["lat"], place["lon"])
        assert stop["cost"] == place["price_estimate"]


def test_destination_switch_respects_each_request(planner):
    first = plan(planner, "Kerala")
    other = plan(planner, "Uttarakhand")
    assert other["is_valid"]
    assert not {s["name"] for s in first["checkpoints"]} & {s["name"] for s in other["checkpoints"]}
    assert first == plan(planner, "Kerala")


@pytest.mark.parametrize("destination,expected", [
    ("Munnar, Kerala", "Munnar Tea Gardens"), ("Mumbai", "Gateway of India Mumbai"),
    ("Kochi", "Fort Kochi"), ("Jaipur, Rajasthan", "Amber Fort Jaipur"),
])
def test_city_results_never_pad_from_another_place(planner, destination, expected):
    data = plan(planner, destination, days=1)
    assert data["is_valid"]
    assert [s["name"] for s in data["checkpoints"]] == [expected]


@pytest.mark.parametrize("region", sorted({p["region"] for p in TOURISM_DATA}))
def test_complete_catalogue_stays_in_region(planner, region):
    assert len(TOURISM_DATA) == len({p["name"] for p in TOURISM_DATA}) == 48
    expected = {p["name"] for p in TOURISM_DATA if p["region"] == region}
    points = qdrant_service.fetch_spatial_matches(region, limit=48)
    assert {p.payload["name"] for p in points} == expected
    for days, tier, budget in [(1, "budget", 3000), (3, "moderate", 10000), (14, "luxury", 30000)]:
        data = plan(planner, region, days, tier)
        stops = data["checkpoints"]
        assert stops and {s["name"] for s in stops} <= expected
        assert len(stops) == len({s["name"] for s in stops})
        assert sum(s["cost"] for s in stops) == data["total_cost"] <= budget
        if len(stops) < days:
            assert not data["is_valid"] and data["validation_errors"]


@pytest.mark.parametrize("query", ["Unknown district", "Beach", "India", "Munnar, Uttarakhand"])
def test_unmatched_destination_is_not_a_fake_trip(planner, query):
    data = plan(planner, query)
    assert not data["checkpoints"] and not data["is_valid"] and data["validation_errors"]


def test_empty_destination(planner):
    assert planner.post(PATH, json={"destination": "   ", "duration_days": 1}).status_code == 422


@pytest.mark.parametrize("ranking", ["not JSON", "[]", "[70]", "[false]", "[1,1]", '[{"name":"Kedarnath"}]'])
def test_invalid_model_rank_does_not_replace_kerala(planner, monkeypatch, ranking):
    monkeypatch.setattr(travel_graph, "generate_text", AsyncMock(return_value=ranking))
    assert plan(planner, "Kerala")["total_cost"] == 2300


def test_cloud_can_only_reorder_the_same_48_places(planner, monkeypatch):
    cloud = Mock()
    cloud.search.return_value = [
        CataloguePoint(TOURISM_DATA[0]),
        CataloguePoint({"name": "Invented Kerala hotel"}),
        CataloguePoint({"name": "Fort Kochi", "lat": 30, "lon": 78, "price_estimate": 1}),
    ]
    monkeypatch.setenv("SMART_TOURISM_CLOUD_RANKING", "1")
    monkeypatch.setattr(qdrant_service, "client", cloud)
    monkeypatch.setattr(settings, "GEMINI_API_KEY", "test")
    monkeypatch.setattr("app.services.qdrant_service.get_query_embedding", lambda query: [0] * 768)
    monkeypatch.setattr(travel_graph, "generate_text", AsyncMock(return_value="[5,4,2,0]"))
    data = plan(planner, "Kerala")
    assert cloud.search.called and data["is_valid"] and data["total_cost"] <= 3000
    assert all(8 <= stop["latitude"] < 13 for stop in data["checkpoints"])
    assert not any("Invented" in stop["name"] for stop in data["checkpoints"])
