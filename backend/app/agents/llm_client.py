import logging
import httpx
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
    """Handles text generation with resilient routing: Groq -> Gemini -> local catalogue."""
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
            logger.error(f"Gemini API generation failed: {e}. Falling back to local catalogue.")
            
    # The planner owns the destination-specific catalogue. No ranking means
    # it should use those matches directly, not invent a default itinerary.
    return "[]"
