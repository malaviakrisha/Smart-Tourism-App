import os
import sys
import pytest

# Add parent directory to sys.path
current_dir = os.path.dirname(os.path.abspath(__file__))
parent_dir = os.path.dirname(current_dir)
sys.path.append(parent_dir)

from app.services.qdrant_service import fetch_spatial_matches

def test_fetch_spatial_matches_structure():
    """Checks that fetch_spatial_matches returns valid structures containing essential geo-spatial payloads."""
    results = fetch_spatial_matches("Rishikesh", limit=3)
    
    assert len(results) > 0
    assert len(results) <= 3
    
    # Verify that first point has the expected payload schema
    first_match = results[0]
    payload = first_match.payload
    
    assert "name" in payload
    assert "lat" in payload
    assert "lon" in payload
    assert "price_estimate" in payload
    assert "category" in payload
    
    assert isinstance(payload["lat"], float)
    assert isinstance(payload["lon"], float)
    assert isinstance(payload["price_estimate"], float)
