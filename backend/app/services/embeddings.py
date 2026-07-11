import logging
import google.generativeai as genai
from app.core.config import settings

logger = logging.getLogger("app.services.embeddings")

if settings.GEMINI_API_KEY:
    genai.configure(api_key=settings.GEMINI_API_KEY)
else:
    logger.warning("GEMINI_API_KEY is not set. Real embeddings will fail until configured.")

def get_document_embedding(text: str) -> list[float]:
    """Generates a 768-dimension embedding for document indexing using text-embedding-004."""
    if not settings.GEMINI_API_KEY:
        raise ValueError("GEMINI_API_KEY environment variable is missing. Cannot generate embeddings.")
        
    try:
        result = genai.embed_content(
            model="models/text-embedding-004",
            content=text,
            task_type="retrieval_document"
        )
        return result['embedding']
    except Exception as e:
        logger.error(f"Failed to generate document embedding: {e}")
        raise e

def get_query_embedding(text: str) -> list[float]:
    """Generates a 768-dimension embedding for queries using text-embedding-004."""
    if not settings.GEMINI_API_KEY:
        raise ValueError("GEMINI_API_KEY environment variable is missing. Cannot generate embeddings.")
        
    try:
        result = genai.embed_content(
            model="models/text-embedding-004",
            content=text,
            task_type="retrieval_query"
        )
        return result['embedding']
    except Exception as e:
        logger.error(f"Failed to generate query embedding: {e}")
        raise e
