import logging
from qdrant_client import QdrantClient
from qdrant_client.http import models
from app.core.config import settings
from app.services.embeddings import get_query_embedding

logger = logging.getLogger("app.services.qdrant")

class QdrantService:
    def __init__(self):
        self.client = None
        self.collection_name = "uttarakhand_tourism"
        # Reference mock data for offline development only (when credentials aren't set)
        self._mock_attractions = [
            {"name": "Kedarnath Temple", "lat": 30.7346, "lon": 79.0669, "price_estimate": 1500.0, "category": "spiritual"},
            {"name": "Rishikesh Laxman Jhula", "lat": 30.1244, "lon": 78.3139, "price_estimate": 100.0, "category": "adventure"},
            {"name": "Valley of Flowers", "lat": 30.7280, "lon": 79.6053, "price_estimate": 500.0, "category": "nature"},
            {"name": "Nainital Lake", "lat": 29.3919, "lon": 79.4547, "price_estimate": 300.0, "category": "leisure"},
            {"name": "Badrinath Temple", "lat": 30.7448, "lon": 79.4912, "price_estimate": 1200.0, "category": "spiritual"},
            {"name": "Mussoorie Mall Road", "lat": 30.4599, "lon": 78.0664, "price_estimate": 400.0, "category": "leisure"},
            {"name": "Har Ki Pauri Haridwar", "lat": 29.9560, "lon": 78.1700, "price_estimate": 50.0, "category": "spiritual"},
            {"name": "Auli Skiing Resort", "lat": 30.5284, "lon": 79.5670, "price_estimate": 2500.0, "category": "adventure"},
            {"name": "Robber's Cave Dehradun", "lat": 30.3752, "lon": 78.0612, "price_estimate": 150.0, "category": "adventure"},
            {"name": "Tungnath Temple", "lat": 30.4885, "lon": 79.2155, "price_estimate": 800.0, "category": "spiritual"}
        ]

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
        """Queries the vector database using real Gemini embeddings and Qdrant. Falls back to mock if not configured."""
        if not self.client or not settings.GEMINI_API_KEY:
            logger.info(f"Qdrant mock search triggered for destination '{destination}' (Offline/Mock)")
            results = []
            dest_lower = destination.lower()
            matched = [a for a in self._mock_attractions if dest_lower in a["name"].lower() or dest_lower in a["category"]]
            unmatched = [a for a in self._mock_attractions if a not in matched]
            ordered = matched + unmatched
            
            class MockScoredPoint:
                def __init__(self, payload):
                    self.payload = payload
                    self.score = 0.95
            
            return [MockScoredPoint(item) for item in ordered[:limit]]
            
        try:
            # 1. Generate real query embedding
            query_vector = get_query_embedding(destination)
            
            # 2. Query Qdrant Cloud
            search_result = self.client.search(
                collection_name=self.collection_name,
                query_vector=query_vector,
                limit=limit
            )
            logger.info(f"Successfully retrieved {len(search_result)} points from Qdrant Cloud.")
            return search_result
        except Exception as e:
            logger.error(f"Qdrant search error: {e}. Falling back to mock results.")
            self.client = None
            res = self.fetch_spatial_matches(destination, limit)
            self.connect() # Attempt reconnect
            return res

qdrant_service = QdrantService()
qdrant_service.connect()
# Automatically attempt collection configuration
qdrant_service.init_collection_with_bq()

# Export helper function for langgraph Planner Node
def fetch_spatial_matches(destination: str, limit: int = 10):
    return qdrant_service.fetch_spatial_matches(destination, limit=limit)
