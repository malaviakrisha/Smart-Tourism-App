import asyncio
import json
import logging
from typing import TypedDict, List, Dict, Any, NotRequired
from langgraph.graph import StateGraph, END
from app.services.catalogue import TOURISM_DATA
from app.services.catalogue_search import match_destination
from app.services.qdrant_service import fetch_spatial_matches
from app.services.firestore_wrapper import check_vendor_slots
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
    interests: NotRequired[list[str]]
    availability_verified: NotRequired[bool]
    availability_note: NotRequired[str | None]

async def planner_node_fn(state: GraphState) -> dict:
    """Constrain both the optional AI and the local fallback to the requested place."""
    destination = state["destination"]
    try:
        matches = await asyncio.wait_for(
            asyncio.to_thread(fetch_spatial_matches, destination, limit=len(TOURISM_DATA)),
            timeout=3.0,
        )
        candidates = [point.payload for point in matches]
    except Exception:
        logger.warning("Using local destination matches after a ranking failure.")
        candidates = match_destination(destination)
    # A stable sort preserves any vector ranking for equally priced stops.
    candidates.sort(key=lambda item: item["price_estimate"])
    if len(candidates) > 1:
        prompt = json.dumps({
            "destination": state["destination"],
            "days": state["duration_days"],
            "preferred_categories": state.get("interests", []),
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

    # Interest preferences rank places. Never silently exclude all other
    # eligible places or relax the selected budget/destination.
    preferred = set(state.get("interests", []))
    if preferred:
        candidates.sort(key=lambda place: place["category"] not in preferred)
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
    """Check the schedule without creating records or promising a reservation."""
    stops = state["raw_itinerary"]
    errors = [state["selection_error"]] if state.get("selection_error") else []
    slots = [(stop["name"], stop.get("time_slot", "09:00 - 11:00")) for stop in stops]
    availability = check_vendor_slots(slots)
    has_unknown = any(availability.get(slot) is None for slot in slots)
    has_closed = any(availability.get(slot) is False for slot in slots)

    for name, time in slots:
        if availability.get((name, time)) is False:
            errors.append(f"Checkpoint '{name}' is overbooked or closed at {time}.")

    total_cost = sum(float(stop.get("cost", 0.0)) for stop in stops)
    if total_cost > state["budget_limit"]:
        errors.append(f"Itinerary cost of ₹{total_cost} exceeds limit of ₹{state['budget_limit']}.")

    verified = bool(slots) and not has_unknown and not has_closed
    if not slots:
        note = None
    elif has_closed:
        note = "At least one suggested slot is listed as unavailable. Nothing is booked."
    elif has_unknown:
        note = "Opening times and availability were not confirmed. Nothing is booked."
    else:
        note = "Listed slots were checked. Nothing is booked."
    return {
        "validation_errors": errors,
        "is_valid": not errors and bool(stops),
        "availability_verified": verified,
        "availability_note": note,
    }


def router_logic(state: GraphState) -> str:
    # Re-ranking the same places cannot repair an unknown or closed time slot.
    # Return explicit partial/error states without repeating provider calls.
    return END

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
