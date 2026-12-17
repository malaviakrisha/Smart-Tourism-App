from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, Field, StringConstraints
from typing import Annotated, List, Literal
import logging
from app.core.security import get_current_user
from app.agents.travel_graph import travel_agent_graph
from app.services.catalogue_search import match_destination

router = APIRouter()
logger = logging.getLogger("app.api.itinerary")

class CheckpointQuery(BaseModel):
    destination: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=100)]
    budget_tier: str = Field("budget", pattern="^(budget|moderate|luxury)$")
    duration_days: int = Field(..., ge=1, le=14)
    interests: List[Literal["adventure", "leisure", "nature", "spiritual"]] = Field(
        default_factory=list, max_length=4, description="Prioritize these categories without excluding the rest"
    )

class CheckpointResponse(BaseModel):
    id: str
    name: str
    latitude: float
    longitude: float
    cost: float
    recommended_hour: str
    day_number: int
    time_slot: str

class ItineraryResponse(BaseModel):
    # Distinguish pre-fix samples labelled as the requested destination.
    catalogue_version: str = "fixed-48-v1"
    destination: str
    region: str | None = None
    duration_days: int
    budget_tier: str
    total_cost: float
    checkpoints: List[CheckpointResponse]
    is_valid: bool
    validation_errors: List[str]
    availability_verified: bool = False
    availability_note: str | None = None

@router.post("/query", response_model=ItineraryResponse)
async def generate_itinerary(
    query: CheckpointQuery,
    user_id: str = Depends(get_current_user)
):
    """Triggers the LangGraph multi-agent orchestration engine to compile an itinerary."""
    try:
        logger.info(f"Received travel query for {query.destination} from user {user_id}")
        
        # Budget rules mapping
        budget_limit = 3000.0
        if query.budget_tier == "moderate":
            budget_limit = 10000.0
        elif query.budget_tier == "luxury":
            budget_limit = 30000.0
            
        initial_state = {
            "user_id": user_id,
            "destination": query.destination,
            "duration_days": query.duration_days,
            "budget_limit": budget_limit,
            "raw_itinerary": [],
            "validation_errors": [],
            "is_valid": False,
            "interests": query.interests,
            "iterations": 0
        }
        
        # Invoke LangGraph agent pipeline
        result = await travel_agent_graph.ainvoke(initial_state)
        
        # Map output list of checkpoints
        checkpoints_out = []
        total_cost = 0.0
        
        raw_list = result.get("raw_itinerary", [])
        for idx, stop in enumerate(raw_list):
            cost_val = float(stop.get("cost", 0.0))
            total_cost += cost_val
            
            checkpoints_out.append(
                CheckpointResponse(
                    id=f"cp_{idx + 1}",
                    name=stop.get("name", "Unknown Attraction"),
                    latitude=float(stop.get("lat", 0.0)),
                    longitude=float(stop.get("lon", 0.0)),
                    cost=cost_val,
                    recommended_hour=stop["recommended_hour"],
                    day_number=stop["day_number"],
                    time_slot=stop["time_slot"],
                )
            )
            
        # Resolve the verified region from the exact same fixed catalogue as
        # the planner. Never derive it from free-text or an LLM response.
        matches = match_destination(query.destination)
        return ItineraryResponse(
            region=matches[0]["region"] if matches else None,
            destination=query.destination,
            duration_days=query.duration_days,
            budget_tier=query.budget_tier,
            total_cost=total_cost,
            checkpoints=checkpoints_out,
            is_valid=result.get("is_valid", False),
            validation_errors=result.get("validation_errors", []),
            availability_verified=result.get("availability_verified", False),
            availability_note=result.get("availability_note"),
        )
        
    except Exception:
        logger.exception("Itinerary generation failed.")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="The planner could not complete this search."
        )
