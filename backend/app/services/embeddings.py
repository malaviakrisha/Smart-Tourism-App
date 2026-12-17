import math

import httpx

from app.core.config import settings

EMBEDDING_MODEL = "gemini-embedding-2"
EMBEDDING_DIMENSIONS = 768
# Separate from the legacy text-embedding-004 collection: equal dimensions
# do not make vectors from different models compatible.
QDRANT_COLLECTION = "india_tourism_gemini_embedding_2_768_v1"


def validate_vector(vector: list[float]) -> list[float]:
    if not isinstance(vector, list) or len(vector) != EMBEDDING_DIMENSIONS:
        raise ValueError("Unexpected embedding dimensions.")
    if not all(type(value) in (int, float) and math.isfinite(value) for value in vector):
        raise ValueError("Embedding contains invalid values.")
    if not any(vector):
        raise ValueError("Embedding is empty.")
    return vector


def _embedding(text: str) -> list[float]:
    if not settings.GEMINI_API_KEY:
        raise ValueError("GEMINI_API_KEY is not configured.")
    response = httpx.post(
        f"https://generativelanguage.googleapis.com/v1beta/models/{EMBEDDING_MODEL}:embedContent",
        headers={"x-goog-api-key": settings.GEMINI_API_KEY},
        json={"content": {"parts": [{"text": text}]}, "output_dimensionality": EMBEDDING_DIMENSIONS},
        timeout=2,
    )
    response.raise_for_status()
    return validate_vector(response.json()["embedding"]["values"])


def get_document_embedding(text: str) -> list[float]:
    return _embedding(f"title: none | text: {text}")


def get_query_embedding(text: str) -> list[float]:
    return _embedding(f"task: search result | query: {text}")
