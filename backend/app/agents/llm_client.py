import logging
import httpx
import json
import time
from app.core.config import settings

logger = logging.getLogger("app.agents.llm_client")

async def call_groq_api(prompt: str, system_instruction: str = "You are a helpful travel assistant.") -> str:
    """Queries Groq LPU Inference using the Llama 3.1 8B Instant model."""
    if not settings.GROQ_API_KEY:
        raise ValueError("GROQ_API_KEY is not configured.")
        
    url = "https://api.groq.com/openai/v1/chat/completions"
    headers = {
        "Authorization": f"Bearer {settings.GROQ_API_KEY}",
        "Content-Type": "application/json"
    }
    payload = {
        "model": "llama-3.1-8b-instant",
        "messages": [
            {"role": "system", "content": system_instruction},
            {"role": "user", "content": prompt}
        ],
        "temperature": 0.2,
        "max_tokens": 1024
    }
    
    async with httpx.AsyncClient() as client:
        # Standard retry loop for HTTP 429
        for attempt in range(3):
            try:
                response = await client.post(url, headers=headers, json=payload, timeout=15.0)
                if response.status_code == 200:
                    data = response.json()
                    return data["choices"][0]["message"]["content"]
                elif response.status_code == 429:
                    wait_time = (2 ** attempt) + 0.5
                    logger.warning(f"Groq API 429 Rate Limit. Retrying in {wait_time}s...")
                    time.sleep(wait_time)
                else:
                    logger.error(f"Groq API failed with status {response.status_code}: {response.text}")
                    break
            except Exception as e:
                logger.error(f"Exception during Groq query: {e}")
                
    raise RuntimeError("Failed to query Groq Cloud after retries.")

async def call_gemini_api(prompt: str, system_instruction: str = "You are a helpful travel assistant.") -> str:
    """Queries Gemini 3.1 Flash-Lite API as fallback."""
    if not settings.GEMINI_API_KEY:
        raise ValueError("GEMINI_API_KEY is not configured.")
        
    # Support modern Gemini endpoints
    # We use v1beta model gemini-1.5-flash (or gemini-2.0-flash / gemini-2.5-flash / gemini-3.1-flash-lite)
    url = f"https://generativelanguage.googleapis.com/v1beta/models/gemini-1.5-flash:generateContent?key={settings.GEMINI_API_KEY}"
    headers = {
        "Content-Type": "application/json"
    }
    payload = {
        "contents": [
            {
                "parts": [
                    {"text": f"{system_instruction}\n\nUser Prompt: {prompt}"}
                ]
            }
        ],
        "generationConfig": {
            "temperature": 0.2,
            "maxOutputTokens": 1024
        }
    }
    
    async with httpx.AsyncClient() as client:
        for attempt in range(3):
            try:
                response = await client.post(url, headers=headers, json=payload, timeout=15.0)
                if response.status_code == 200:
                    data = response.json()
                    return data["candidates"][0]["content"]["parts"][0]["text"]
                elif response.status_code == 429:
                    wait_time = (2 ** attempt) + 0.5
                    logger.warning(f"Gemini API 429 Rate Limit. Retrying in {wait_time}s...")
                    time.sleep(wait_time)
                else:
                    logger.error(f"Gemini API failed with status {response.status_code}: {response.text}")
                    break
            except Exception as e:
                logger.error(f"Exception during Gemini query: {e}")
                
    raise RuntimeError("Failed to query Gemini API after retries.")

async def generate_text(prompt: str, system_instruction: str = "You are a helpful travel assistant.") -> str:
    """Handles text generation with resilient routing: Groq -> Gemini -> Local Mock."""
    # Attempt 1: Groq Cloud
    if settings.GROQ_API_KEY:
        try:
            logger.info("Routing query to Groq Cloud...")
            return await call_groq_api(prompt, system_instruction)
        except Exception as e:
            logger.warning(f"Groq Cloud generation failed: {e}. Attempting Gemini fallback...")
            
    # Attempt 2: Gemini API
    if settings.GEMINI_API_KEY:
        try:
            logger.info("Routing query to Gemini API (Fallback)...")
            return await call_gemini_api(prompt, system_instruction)
        except Exception as e:
            logger.error(f"Gemini API generation failed: {e}. Falling back to Local Mock.")
            
    # Attempt 3: Local Mock Generation (when offline or no API keys are provided)
    logger.info("Generating text using Local Mock generation engine.")
    return generate_local_mock_itinerary_json(prompt)

def generate_local_mock_itinerary_json(prompt: str) -> str:
    """Generate a valid mock JSON payload for itinerary queries when offline."""
    # We parse the prompt string to extract the destination name or make a generic one.
    destination = "Uttarakhand"
    if "destination is" in prompt:
        parts = prompt.split("destination is")
        if len(parts) > 1:
            destination = parts[1].split(".")[0].strip(" '\"")
            
    # Return structured schedule format matching travel graph requirements
    mock_data = [
        {
            "name": f"Har Ki Pauri, {destination}",
            "lat": 29.9560,
            "lon": 78.1700,
            "cost": 50.0,
            "time_slot": "09:00 - 11:00"
        },
        {
            "name": f"Rishikesh Laxman Jhula, {destination}",
            "lat": 30.1244,
            "lon": 78.3139,
            "cost": 150.0,
            "time_slot": "12:00 - 14:00"
        },
        {
            "name": f"Robber's Cave, {destination}",
            "lat": 30.3752,
            "lon": 78.0612,
            "cost": 100.0,
            "time_slot": "15:00 - 17:00"
        }
    ]
    return json.dumps(mock_data)
