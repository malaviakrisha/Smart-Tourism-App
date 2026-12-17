"""Optional read-only ranking of the bundled 48 attractions."""
import logging
import os
from dataclasses import dataclass

from qdrant_client import QdrantClient

from app.core.config import settings
from app.services.catalogue import TOURISM_DATA
from app.services.catalogue_search import match_destination
from app.services.embeddings import QDRANT_COLLECTION, get_query_embedding

logger = logging.getLogger(__name__)


@dataclass(frozen=True)
class CataloguePoint:
    payload: dict
    score: float | None = None


class QdrantService:
    def __init__(self):
        self.client = None
        self.collection_name = QDRANT_COLLECTION

    def fetch_spatial_matches(self, destination: str, limit: int = 10, *, use_vector: bool = True):
        if limit < 1:
            return []
        matches = match_destination(destination)
        if (use_vector and len(matches) > 1 and os.getenv("SMART_TOURISM_CLOUD_RANKING") == "1"
                and settings.GEMINI_API_KEY and (self.client is not None or settings.QDRANT_HOST)):
            try:
                vector = get_query_embedding(destination)
                if self.client is None:
                    self.client = QdrantClient(
                        url=settings.QDRANT_HOST, api_key=settings.QDRANT_API_KEY or None,
                        timeout=2,
                    )
                points = self.client.search(
                    collection_name=self.collection_name, query_vector=vector,
                    limit=len(TOURISM_DATA),
                )
                order = {}
                for index, point in enumerate(points):
                    name = (point.payload or {}).get("name")
                    if isinstance(name, str):
                        order.setdefault(name.casefold(), index)
                matches.sort(key=lambda place: order.get(place["name"].casefold(), len(TOURISM_DATA)))
            except Exception:
                logger.warning("Vector ranking unavailable; using local matches.")
        return [CataloguePoint(item) for item in matches[:limit]]


qdrant_service = QdrantService()


def fetch_spatial_matches(destination: str, limit: int = 10, *, use_vector: bool = True):
    return qdrant_service.fetch_spatial_matches(destination, limit, use_vector=use_vector)
