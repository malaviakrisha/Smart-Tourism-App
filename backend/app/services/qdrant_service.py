import logging
from qdrant_client import QdrantClient
from qdrant_client.http import models
from app.core.config import settings
from app.services.embeddings import get_query_embedding

logger = logging.getLogger("app.services.qdrant")

class QdrantService:
    def __init__(self):
        self.client = None
        self.collection_name = "india_tourism"
        # Reference mock data for offline development only (when credentials aren't set)
        self._mock_attractions = [
            # Uttarakhand
            {"name": "Kedarnath Temple", "lat": 30.7346, "lon": 79.0669, "price_estimate": 1500.0, "category": "spiritual"},
            {"name": "Rishikesh Laxman Jhula", "lat": 30.1244, "lon": 78.3139, "price_estimate": 100.0, "category": "adventure"},
            {"name": "Valley of Flowers", "lat": 30.7280, "lon": 79.6053, "price_estimate": 500.0, "category": "nature"},
            {"name": "Nainital Lake", "lat": 29.3919, "lon": 79.4547, "price_estimate": 300.0, "category": "leisure"},
            {"name": "Badrinath Temple", "lat": 30.7448, "lon": 79.4912, "price_estimate": 1200.0, "category": "spiritual"},
            {"name": "Mussoorie Mall Road", "lat": 30.4599, "lon": 78.0664, "price_estimate": 400.0, "category": "leisure"},
            {"name": "Har Ki Pauri Haridwar", "lat": 29.9560, "lon": 78.1700, "price_estimate": 50.0, "category": "spiritual"},
            {"name": "Auli Skiing Resort", "lat": 30.5284, "lon": 79.5670, "price_estimate": 2500.0, "category": "adventure"},
            {"name": "Robber's Cave Dehradun", "lat": 30.3752, "lon": 78.0612, "price_estimate": 150.0, "category": "adventure"},
            {"name": "Tungnath Temple", "lat": 30.4885, "lon": 79.2155, "price_estimate": 800.0, "category": "spiritual"},
            # Kerala
            {"name": "Alleppey Backwaters Kerala", "lat": 9.4981, "lon": 76.3388, "price_estimate": 3500.0, "category": "leisure"},
            {"name": "Munnar Tea Gardens", "lat": 10.0889, "lon": 77.0595, "price_estimate": 800.0, "category": "nature"},
            {"name": "Kovalam Beach Kerala", "lat": 8.3988, "lon": 76.9785, "price_estimate": 500.0, "category": "leisure"},
            {"name": "Periyar Wildlife Sanctuary Thekkady", "lat": 9.5785, "lon": 77.1682, "price_estimate": 2000.0, "category": "nature"},
            {"name": "Fort Kochi", "lat": 9.9658, "lon": 76.2421, "price_estimate": 600.0, "category": "leisure"},
            {"name": "Varkala Cliff Beach Kerala", "lat": 8.7379, "lon": 76.7163, "price_estimate": 400.0, "category": "leisure"},
            # Goa
            {"name": "Baga Beach Goa", "lat": 15.5547, "lon": 73.7519, "price_estimate": 700.0, "category": "leisure"},
            {"name": "Basilica of Bom Jesus Old Goa", "lat": 15.5009, "lon": 73.9116, "price_estimate": 100.0, "category": "spiritual"},
            {"name": "Dudhsagar Waterfalls Goa", "lat": 15.3147, "lon": 74.3145, "price_estimate": 1500.0, "category": "adventure"},
            # Rajasthan
            {"name": "Amber Fort Jaipur", "lat": 26.9855, "lon": 75.8513, "price_estimate": 600.0, "category": "leisure"},
            {"name": "City Palace Udaipur", "lat": 24.5754, "lon": 73.6833, "price_estimate": 500.0, "category": "leisure"},
            {"name": "Mehrangarh Fort Jodhpur", "lat": 26.2980, "lon": 73.0185, "price_estimate": 700.0, "category": "leisure"},
            {"name": "Jaisalmer Desert Camp", "lat": 26.9157, "lon": 70.9083, "price_estimate": 3000.0, "category": "adventure"},
            # Maharashtra
            {"name": "Gateway of India Mumbai", "lat": 18.9217, "lon": 72.8347, "price_estimate": 100.0, "category": "leisure"},
            {"name": "Ajanta Ellora Caves Aurangabad", "lat": 20.5518, "lon": 75.7033, "price_estimate": 800.0, "category": "leisure"},
            # Tamil Nadu
            {"name": "Meenakshi Temple Madurai", "lat": 9.9195, "lon": 78.1193, "price_estimate": 200.0, "category": "spiritual"},
            {"name": "Marina Beach Chennai", "lat": 13.0500, "lon": 80.2824, "price_estimate": 50.0, "category": "leisure"},
            {"name": "Ooty Nilgiri Hills", "lat": 11.4102, "lon": 76.6950, "price_estimate": 700.0, "category": "nature"},
            # Karnataka
            {"name": "Mysore Palace", "lat": 12.3052, "lon": 76.6552, "price_estimate": 400.0, "category": "leisure"},
            {"name": "Hampi Ruins Karnataka", "lat": 15.3350, "lon": 76.4600, "price_estimate": 600.0, "category": "leisure"},
            # Himachal Pradesh
            {"name": "Manali Solang Valley", "lat": 32.3190, "lon": 77.1490, "price_estimate": 2000.0, "category": "adventure"},
            {"name": "Shimla Mall Road", "lat": 31.1048, "lon": 77.1734, "price_estimate": 300.0, "category": "leisure"},
            # Kashmir
            {"name": "Dal Lake Srinagar", "lat": 34.0836, "lon": 74.7972, "price_estimate": 1200.0, "category": "leisure"},
            {"name": "Gulmarg Gondola Ski Resort", "lat": 34.0484, "lon": 74.3805, "price_estimate": 3000.0, "category": "adventure"},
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
