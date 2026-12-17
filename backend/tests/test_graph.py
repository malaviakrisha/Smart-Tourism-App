import os
import sys
import pytest

# Add parent directory to sys.path
current_dir = os.path.dirname(os.path.abspath(__file__))
parent_dir = os.path.dirname(current_dir)
sys.path.append(parent_dir)

from app.agents.travel_graph import planner_node_fn, validator_node_fn, router_logic, GraphState

@pytest.mark.asyncio
async def test_planner_compilation():
    """Tests that the Planner node generates a structured raw itinerary list successfully."""
    state: GraphState = {
        "user_id": "test_user_id",
        "destination": "Kedarnath",
        "duration_days": 2,
        "budget_limit": 5000.0,
        "raw_itinerary": [],
        "validation_errors": [],
        "is_valid": False,
        "iterations": 0
    }
    
    result = await planner_node_fn(state)
    
    assert "raw_itinerary" in result
    assert isinstance(result["raw_itinerary"], list)
    assert len(result["raw_itinerary"]) > 0
    assert result["iterations"] == 1

def test_validator_operational_pass():
    """Tests that the Validator node passes standard reasonable itineraries under budget."""
    state: GraphState = {
        "user_id": "test_user_id",
        "destination": "Mussoorie",
        "duration_days": 2,
        "budget_limit": 5000.0,
        "raw_itinerary": [
            {
                "name": "Mussoorie Mall Road",
                "lat": 30.4599,
                "lon": 78.0664,
                "cost": 400.0,
                "time_slot": "09:00 - 11:00"
            }
        ],
        "validation_errors": [],
        "is_valid": False,
        "iterations": 1
    }
    
    result = validator_node_fn(state)
    
    assert result["is_valid"] is True
    assert len(result["validation_errors"]) == 0

def test_validator_budget_exceeded():
    """Verifies that the Validator node catches budget breaches and logs the error successfully."""
    state: GraphState = {
        "user_id": "test_user_id",
        "destination": "Auli",
        "duration_days": 2,
        "budget_limit": 1000.0, # Very low budget
        "raw_itinerary": [
            {
                "name": "Auli Skiing Resort",
                "lat": 30.5284,
                "lon": 79.5670,
                "cost": 2500.0, # Exceeds budget
                "time_slot": "09:00 - 11:00"
            }
        ],
        "validation_errors": [],
        "is_valid": False,
        "iterations": 1
    }
    
    result = validator_node_fn(state)
    
    assert result["is_valid"] is False
    assert any("exceeds limit" in err for err in result["validation_errors"])

def test_validator_overbooking_detection(monkeypatch):
    """Verify a known closed slot with a synthetic response."""
    monkeypatch.setattr(
        "app.agents.travel_graph.check_vendor_slots", lambda slots: dict.fromkeys(slots, False)
    )
    state: GraphState = {
        "user_id": "test_user_id",
        "destination": "Valley of Flowers",
        "duration_days": 2,
        "budget_limit": 5000.0,
        "raw_itinerary": [
            {
                "name": "Valley of Flowers National Park",
                "lat": 30.7280,
                "lon": 79.6053,
                "cost": 500.0,
                "time_slot": "09:00 - 11:00"
            }
        ],
        "validation_errors": [],
        "is_valid": False,
        "iterations": 1
    }
    
    result = validator_node_fn(state)
    
    assert result["is_valid"] is False
    assert any("overbooked" in err for err in result["validation_errors"])

def test_router_logic():
    """Tests the LangGraph routing logic rules."""
    # Scenario A: Valid plan -> End
    state_valid: GraphState = {
        "user_id": "test",
        "destination": "test",
        "duration_days": 2,
        "budget_limit": 5000.0,
        "raw_itinerary": [],
        "validation_errors": [],
        "is_valid": True,
        "iterations": 1
    }
    assert router_logic(state_valid) == "__end__"
    
    # Scenario B: A rejected result returns to the caller without a retry
    state_invalid: GraphState = {
        "user_id": "test",
        "destination": "test",
        "duration_days": 2,
        "budget_limit": 5000.0,
        "raw_itinerary": [],
        "validation_errors": ["Budget breach"],
        "is_valid": False,
        "iterations": 1
    }
    assert router_logic(state_invalid) == "__end__"
    
    # Scenario C: Invalid plan, iterations >= 3 -> Force End
    state_max_loops: GraphState = {
        "user_id": "test",
        "destination": "test",
        "duration_days": 2,
        "budget_limit": 5000.0,
        "raw_itinerary": [],
        "validation_errors": ["Budget breach"],
        "is_valid": False,
        "iterations": 3
    }
    assert router_logic(state_max_loops) == "__end__"
