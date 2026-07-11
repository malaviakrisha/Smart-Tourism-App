import json
import logging
from typing import TypedDict, List, Dict, Any
from langgraph.graph import StateGraph, END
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

async def planner_node_fn(state: GraphState) -> dict:
    """Queries vector storage and compiles a spatial-temporal itinerary draft."""
    destination = state["destination"]
    iterations = state.get("iterations", 0) + 1
    
    # Execute RAG query against Qdrant Cloud
    matches = fetch_spatial_matches(destination, limit=10)
    
    # Format vector context
    context_lines = []
    for idx, m in enumerate(matches):
        p = m.payload
        context_lines.append(
            f"- Location: {p.get('name')}, Lat: {p.get('lat')}, Lon: {p.get('lon')}, Est Cost: ₹{p.get('price_estimate', 0)}"
        )
    context_text = "\n".join(context_lines)
    
    # Base instructions for drafting itinerary
    system_instruction = (
        "You are an expert travel planner agent. You generate structural itineraries in valid JSON. "
        "Your output must be a raw JSON array of objects only, containing precisely the keys: "
        "'name', 'lat', 'lon', 'cost', 'time_slot', 'recommended_hour', 'day_number'. "
        "'day_number' is an integer starting from 1 representing which day of the trip this stop belongs to. "
        "Distribute stops evenly across all days. Keep your answer strictly to JSON."
    )
    
    # Handle feedback loop (if validator logged errors on previous run)
    feedback_prompt = ""
    if state["validation_errors"]:
        feedback_prompt = (
            f"\n\nCRITICAL FIX NEEDED: Your previous itinerary draft was rejected with the following errors:\n"
            + "\n".join([f"- {err}" for err in state["validation_errors"]])
            + "\n\nPlease modify the itinerary. Change the overbooked spots, select alternative times, "
            f"or reduce the cost to stay within the budget limit of ₹{state['budget_limit']}."
        )
        
    prompt = (
        f"Generate a {state['duration_days']}-day itinerary for '{destination}' with EXACTLY {state['duration_days'] * 2} or more total stops.\n"
        f"Spread the stops evenly — approximately 2-3 stops per day across all {state['duration_days']} days.\n"
        f"Use the following available attractions as your reference (use ONLY attractions from this destination region):\n{context_text}\n"
        f"Available budget limit: ₹{state['budget_limit']}\n"
        f"{feedback_prompt}\n"
        "Draft a structured sequence of checkpoints. "
        "Provide your output ONLY as a raw JSON list of checkpoint objects with format:\n"
        '[\n  {"name": "Attraction Name", "lat": 30.12, "lon": 78.34, "cost": 500, "time_slot": "09:00 - 11:00", "recommended_hour": "morning", "day_number": 1}\n]'
    )
    
    # Call the API client (Groq Llama 3 -> Gemini Fallback -> Mock fallback)
    llm_output = await generate_text(prompt, system_instruction)
    
    # Parse output to verify JSON array format
    clean_itinerary = []
    try:
        # Strip potential markdown tick wraps (e.g. ```json ... ```)
        cleaned = llm_output.strip()
        if cleaned.startswith("```json"):
            cleaned = cleaned[7:]
        if cleaned.endswith("```"):
            cleaned = cleaned[:-3]
        cleaned = cleaned.strip()
        
        parsed = json.loads(cleaned)
        if isinstance(parsed, list):
            clean_itinerary = parsed
        else:
            logger.warning("LLM didn't return a JSON array list.")
    except Exception as e:
        logger.error(f"Failed to parse LLM itinerary JSON: {e}. Output was: {llm_output}")
        # Programmatic RAG fallback using context matches if JSON parsing failed
        clean_itinerary = [
            {
                "name": m.payload["name"],
                "lat": m.payload["lat"],
                "lon": m.payload["lon"],
                "cost": m.payload["price_estimate"],
                "time_slot": "09:00 - 11:00",
                "recommended_hour": "morning"
            }
            for m in matches[:state["duration_days"] * 2] # 2 stops per day
        ]
        
    return {
        "raw_itinerary": clean_itinerary, 
        "validation_errors": [],
        "iterations": iterations
    }

def validator_node_fn(state: GraphState) -> dict:
    """Verifies each itinerary checkpoint against live Firestore vendor configurations."""
    errors = []
    total_cost = 0.0
    raw_itinerary = state["raw_itinerary"]
    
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
