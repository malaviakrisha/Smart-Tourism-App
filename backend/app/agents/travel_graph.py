import json
import logging
from typing import TypedDict, List, Dict, Any
from langgraph.graph import StateGraph, END
from app.services.catalogue import TOURISM_DATA
from app.services.qdrant_service import fetch_spatial_matches
from app.services.firestore_wrapper import check_vendor_availability
from app.agents.llm_client import generate_text

logger = logging.getLogger("app.agents.travel_graph")

class GraphState(TypedDict):
    user_id: str
    destination: str
    duration_days: int
    budget_limit: float
    raw_itinerary: List[Dict[str, Any]]
    validation_errors: List[str]
    is_valid: bool
    iterations: int
    selection_error: str

async def planner_node_fn(state: GraphState) -> dict:
    """Constrain both the optional AI and the local fallback to the requested place."""
    matches = fetch_spatial_matches(state["destination"], limit=len(TOURISM_DATA))
    candidates = [point.payload for point in matches]
    # A stable sort preserves any vector ranking for equally priced stops.
    candidates.sort(key=lambda item: item["price_estimate"])
    if len(candidates) > 1:
        prompt = json.dumps({
            "destination": state["destination"],
            "days": state["duration_days"],
            "budget_inr": state["budget_limit"],
            "feedback": state.get("validation_errors", []),
            "options": [
                {"id": i, "name": place["name"], "cost": place["price_estimate"]}
                for i, place in enumerate(candidates)
            ],
        })
        answer = await generate_text(
            prompt, "Rank these places for this trip. Return a JSON array of unique integer IDs only."
        )
        try:
            ranking = json.loads(answer)
            if (isinstance(ranking, list) and ranking
                    and all(type(i) is int and 0 <= i < len(candidates) for i in ranking)
                    and len(set(ranking)) == len(ranking)):
                ranking.extend(i for i in range(len(candidates)) if i not in ranking)
                candidates = [candidates[i] for i in ranking]
        except (ValueError, TypeError, RecursionError):
            logger.warning("Invalid ranking; using local destination matches.")

    days = state["duration_days"]
    remaining = state["budget_limit"]
    # Reserve enough for one place per day when the catalogue allows it.
    cheapest = sorted(place["price_estimate"] for place in candidates)
    target = min(days, len(cheapest))
    while target and sum(cheapest[:target]) > remaining:
        target -= 1
    selected = []
    for i, item in enumerate(candidates):
        needed = max(0, target - len(selected) - 1)
        reserve = sum(sorted(p["price_estimate"] for p in candidates[i + 1:])[:needed])
        if item["price_estimate"] + reserve <= remaining:
            selected.append(item)
            remaining -= item["price_estimate"]
        if len(selected) == days * 2:
            break

    # Keep each place's catalogue coordinates and cost, even with AI ranking.
    stops = []
    base, extra = divmod(len(selected), days)
    for day in range(1, days + 1):
        for index in range(base + (day <= extra)):
            item = selected[len(stops)]
            stops.append({
                "name": item["name"], "lat": item["lat"], "lon": item["lon"],
                "cost": item["price_estimate"], "day_number": day,
                "time_slot": "09:00 - 11:00" if index == 0 else "14:00 - 16:00",
                "recommended_hour": "morning" if index == 0 else "afternoon",
            })

    selection_error = ""
    if not candidates:
        selection_error = "No matching attractions. Try another city or region."
    elif not stops:
        selection_error = "No matching attractions within this budget. Try a higher budget."
    elif len(stops) < days:
        selection_error = "Too few matching stops for every day. Try fewer days or a wider region."
    return {
        "raw_itinerary": stops,
        "selection_error": selection_error,
        "validation_errors": [],
        "iterations": state.get("iterations", 0) + 1,
    }


def validator_node_fn(state: GraphState) -> dict:
    """Verifies each itinerary checkpoint against live Firestore vendor configurations."""
    errors = []
    total_cost = 0.0
    raw_itinerary = state["raw_itinerary"]
    if state.get("selection_error"):
        errors.append(state["selection_error"])

    logger.info(f"Validator running on draft containing {len(raw_itinerary)} stops.")
    
    for idx, stop in enumerate(raw_itinerary):
        name = stop.get("name")
        time_slot = stop.get("time_slot", "09:00 - 11:00")
        cost = float(stop.get("cost", 0.0))
        
        # Verify availability in Firestore
        available = check_vendor_availability(name, time_slot)
        if not available:
            errors.append(f"Checkpoint '{name}' is overbooked or closed at {time_slot}.")
            
        total_cost += cost
         
    if total_cost > state["budget_limit"]:
        errors.append(f"Itinerary cost of ₹{total_cost} exceeds limit of ₹{state['budget_limit']}.")
         
    is_valid = len(errors) == 0
    logger.info(f"Validation finished. Valid: {is_valid}. Errors logged: {len(errors)}")
    
    return {
        "validation_errors": errors,  
        "is_valid": is_valid
    }

def router_logic(state: GraphState) -> str:
    """Determines whether to emit the validated plan or route back to the planner."""
    if state["is_valid"]:
        logger.info("Plan is valid. Ending graph execution.")
        return END
        
    if state.get("selection_error"):
        return END

    if state.get("iterations", 0) >= 3:
        logger.warning("Maximum iterations exceeded in travel graph loop. Ending to avoid infinite loop.")
        return END
        
    logger.info("Plan failed validation. Routing back to Planner node.")
    return "planner"

# Build the LangGraph State Machine
builder = StateGraph(GraphState)
builder.add_node("planner", planner_node_fn)
builder.add_node("validator", validator_node_fn)

builder.set_entry_point("planner")
builder.add_edge("planner", "validator")
builder.add_conditional_edges(
    "validator", 
    router_logic, 
    {
        "planner": "planner", 
        END: END
    }
)

travel_agent_graph = builder.compile()
