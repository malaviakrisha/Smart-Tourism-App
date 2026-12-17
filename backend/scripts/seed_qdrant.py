import os
import sys
import uuid
from dotenv import load_dotenv

# Ensure the parent directory is in sys.path so we can import app modules
current_dir = os.path.dirname(os.path.abspath(__file__))
parent_dir = os.path.dirname(current_dir)
sys.path.append(parent_dir)

# Load environment variables
load_dotenv(os.path.join(parent_dir, ".env"))

from qdrant_client import QdrantClient
from qdrant_client.http import models
from app.core.config import settings
from app.services.embeddings import get_document_embedding

from app.services.catalogue import TOURISM_DATA

def seed_qdrant():
    print("Initializing Qdrant client...")
    if not settings.QDRANT_HOST or not settings.QDRANT_API_KEY:
        print("ERROR: QDRANT_HOST or QDRANT_API_KEY environment variables are missing.")
        sys.exit(1)
    if not settings.GEMINI_API_KEY:
        print("ERROR: GEMINI_API_KEY environment variable is missing.")
        sys.exit(1)

    client = QdrantClient(
        url=settings.QDRANT_HOST,
        api_key=settings.QDRANT_API_KEY,
    )
    
    collection_name = "india_tourism"
    
    # Check collections
    collections = client.get_collections().collections
    exists = any(c.name == collection_name for c in collections)
    
    if exists:
        print(f"Collection '{collection_name}' already exists. Re-creating...")
        client.delete_collection(collection_name=collection_name)
        
    print(f"Creating collection '{collection_name}' with 768 dimensions and BQ enabled...")
    client.create_collection(
        collection_name=collection_name,
        vectors_config=models.VectorParams(
            size=768, # Gemini embedding size
            distance=models.Distance.COSINE
        ),
        quantization_config=models.BinaryQuantization(
            binary=models.BinaryQuantizationConfig(
                always_ram=True
            )
        )
    )

    print("Generating embeddings and upserting points...")
    points = []
    for idx, item in enumerate(TOURISM_DATA):
        print(f"[{idx+1}/{len(TOURISM_DATA)}] Embedding: {item['name']}...")
        
        # We concatenate name and description for rich semantic indexing
        text_chunk = f"Destination: {item['name']}. Description: {item['description']} Category: {item['category']}."
        
        vector = get_document_embedding(text_chunk)
        
        payload = {
            "name": item["name"],
            "description": item["description"],
            "lat": item["lat"],
            "lon": item["lon"],
            "price_estimate": item["price_estimate"],
            "category": item["category"]
        }
        
        points.append(
            models.PointStruct(
                id=str(uuid.uuid4()),
                vector=vector,
                payload=payload
            )
        )
        
    client.upsert(
        collection_name=collection_name,
        points=points
    )
    
    print("SUCCESS: Successfully seeded Qdrant Vector DB with real Uttarakhand tourism checkpoints!")

if __name__ == "__main__":
    seed_qdrant()
