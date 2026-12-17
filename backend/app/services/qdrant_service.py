import logging
import re
from dataclasses import dataclass
from app.services.catalogue import TOURISM_DATA
from qdrant_client import QdrantClient
from qdrant_client.http import models
from app.core.config import settings
from app.services.embeddings import get_query_embedding

logger = logging.getLogger("app.services.qdrant")

@dataclass(frozen=True)
class CataloguePoint:
    payload: dict
    score: float | None = None


def _location_words(value: str) -> set[str]:
    return set(re.findall(r"\w+", value.casefold())) - {"india", "and", "the"}


class QdrantService:
    def __init__(self):
        self.client = None
        self.collection_name = "india_tourism"

    def connect(self):
        if settings.QDRANT_HOST:
            try:
                self.client = QdrantClient(
                    url=settings.QDRANT_HOST,
                    api_key=settings.QDRANT_API_KEY,
                )
                logger.info("Connected to Qdrant Cloud.")
            except Exception as e:
                logger.error(f"Failed to connect to Qdrant Cloud: {e}. Using mock mode.")
                self.client = None
        else:
            logger.warning("QDRANT_HOST is not set. Operating in offline/mock vector search mode.")

    def init_collection_with_bq(self):
        """Initializes the collection with Binary Quantization (BQ) for 32x RAM efficiency."""
        if not self.client:
            logger.warning("Skipping Qdrant collection initialization: Client not connected.")
            return False
            
        try:
            # Check if collection already exists
            collections = self.client.get_collections().collections
            exists = any(c.name == self.collection_name for c in collections)
            
            if not exists:
                self.client.create_collection(
                    collection_name=self.collection_name,
                    vectors_config=models.VectorParams(
                        size=768, # Gemini text-embedding-004 dimensions
                        distance=models.Distance.COSINE
                    ),
                    # Binary Quantization configuration reduces memory size from 4 bytes to 1 bit per dimension (96.8% saving)
                    quantization_config=models.BinaryQuantization(
                        binary=models.BinaryQuantizationConfig(
                            always_ram=True
                        )
                    )
                )
                logger.info(f"Created Qdrant collection '{self.collection_name}' with Binary Quantization enabled (768 dimensions).")
            else:
                logger.info(f"Qdrant collection '{self.collection_name}' already exists.")
            return True
        except Exception as e:
            logger.error(f"Error creating collection: {e}")
            return False

    def fetch_spatial_matches(self, destination: str, limit: int = 10):
        """Never pad a destination with unrelated attractions, even during cloud outages."""
        words = _location_words(destination)
        if not words or limit < 1:
            return []
        matches = [
            item for item in TOURISM_DATA
            if words <= _location_words(f"{item['name']} {item['region']}")
        ]
        # Generic terms such as "beach" are not a unique destination.
        if len({item["region"] for item in matches}) > 1:
            return []

        # Qdrant may rank the matching names but cannot inject new places,
        # coordinates or prices. Legacy payloads may have no region field.
        if len(matches) > 1 and self.client and settings.GEMINI_API_KEY:
            try:
                points = self.client.search(
                    collection_name=self.collection_name,
                    query_vector=get_query_embedding(destination),
                    limit=len(TOURISM_DATA),
                )
                order = {}
                for index, point in enumerate(points):
                    name = (point.payload or {}).get("name")
                    if isinstance(name, str):
                        order.setdefault(name.casefold(), index)
                matches.sort(key=lambda place: order.get(place["name"].casefold(), len(TOURISM_DATA)))
            except Exception:
                logger.warning("Using local matches because vector ranking was unavailable.")
        return [CataloguePoint(item) for item in matches[:limit]]


qdrant_service = QdrantService()
qdrant_service.connect()
# Automatically attempt collection configuration
qdrant_service.init_collection_with_bq()

# Export helper function for langgraph Planner Node
def fetch_spatial_matches(destination: str, limit: int = 10):
    return qdrant_service.fetch_spatial_matches(destination, limit=limit)
