"""Optional ranking only. Without an explicit opt-in, use the free local catalogue."""
import asyncio
import logging
import os

import httpx

from app.core.config import settings

logger = logging.getLogger(__name__)
PROVIDER_TIMEOUT = 2.5


async def _post(url: str, headers: dict, payload: dict) -> dict:
    async with httpx.AsyncClient(timeout=2) as client:
        response = await client.post(url, headers=headers, json=payload)
        response.raise_for_status()
        return response.json()


async def call_groq_api(prompt: str, system_instruction: str) -> str:
    data = await _post(
        "https://api.groq.com/openai/v1/chat/completions",
        {"Authorization": f"Bearer {settings.GROQ_API_KEY}"},
        {
            "model": os.getenv("GROQ_MODEL") or "openai/gpt-oss-20b",
            "messages": [
                {"role": "system", "content": system_instruction},
                {"role": "user", "content": prompt},
            ],
            "temperature": 0.2,
            "max_completion_tokens": 1024,
        },
    )
    return data["choices"][0]["message"]["content"]


async def call_gemini_api(prompt: str, system_instruction: str) -> str:
    model = os.getenv("GEMINI_MODEL") or "gemini-3.1-flash-lite"
    data = await _post(
        f"https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent",
        {"x-goog-api-key": settings.GEMINI_API_KEY},
        {
            "system_instruction": {"parts": [{"text": system_instruction}]},
            "contents": [{"parts": [{"text": prompt}]}],
            "generationConfig": {"temperature": 0.2, "maxOutputTokens": 1024},
        },
    )
    return data["candidates"][0]["content"]["parts"][0]["text"]


async def generate_text(prompt: str, system_instruction: str) -> str:
    if os.getenv("SMART_TOURISM_CLOUD_RANKING") != "1":
        return "[]"
    for key, provider in [
        (settings.GROQ_API_KEY, call_groq_api),
        (settings.GEMINI_API_KEY, call_gemini_api),
    ]:
        if not key:
            continue
        try:
            answer = await asyncio.wait_for(provider(prompt, system_instruction), timeout=PROVIDER_TIMEOUT)
            if isinstance(answer, str) and answer.strip():
                return answer
        except (asyncio.TimeoutError, httpx.HTTPError, ValueError, TypeError, KeyError, IndexError):
            # One bounded attempt per service; rate limits also fall through.
            # Don't print provider responses, URLs or credentials.
            logger.warning("Optional ranking provider unavailable; trying a fallback.")
    return "[]"
