from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, Field, StringConstraints
from typing import Annotated, List
import logging
from app.core.security import get_current_user
from app.agents.travel_graph import travel_agent_graph

router = APIRouter()
logger = logging.getLogger("app.api.itinerary")

class CheckpointQuery(BaseModel):
    destination: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=100)]
    budget_tier: str = Field("budget", pattern="^(budget|moderate|luxury)$")
    duration_days: int = Field(..., ge=1, le=14)
    interests: List[str] = Field(default_factory=list, description="User category preferences")

class CheckpointResponse(BaseModel):
    id: str
    name: str
    latitude: float
    longitude: float
    cost: float
    recommended_hour: str

class ItineraryResponse(BaseModel):
    # Distinguish pre-fix samples labelled as the requested destination.
    catalogue_version: str = "fixed-48-v1"
    destination: str
    duration_days: int
    budget_tier: str
    total_cost: float
    checkpoints: List[CheckpointResponse]
    is_valid: bool
    validation_errors: List[str]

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
                    recommended_hour=stop.get("recommended_hour", stop.get("time_slot", "morning"))
                )
            )
            
        return ItineraryResponse(
            destination=query.destination,
            duration_days=query.duration_days,
            budget_tier=query.budget_tier,
            total_cost=total_cost,
            checkpoints=checkpoints_out,
            is_valid=result.get("is_valid", False),
            validation_errors=result.get("validation_errors", [])
        )
        
    except Exception as e:
        logger.error(f"Error in itinerary generation: {e}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to generate itinerary: {str(e)}"
        )
