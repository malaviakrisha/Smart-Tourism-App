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

# Define Uttarakhand tourism destinations
TOURISM_DATA = [
    {
        "name": "Kedarnath Temple",
        "description": "Kedarnath Temple is a sacred Hindu temple dedicated to Shiva located on the Garhwal Himalayan range near the Mandakini river in Uttarakhand, India. It is part of Chota Char Dham pilgrimage sites.",
        "lat": 30.7346,
        "lon": 79.0669,
        "price_estimate": 1500.0,
        "category": "spiritual"
    },
    {
        "name": "Badrinath Temple",
        "description": "Badrinath Temple is a Hindu temple dedicated to Vishnu situated in the town of Badrinath in Uttarakhand, India. The temple is one of the four Char Dham pilgrimage sites on the Alaknanda River.",
        "lat": 30.7448,
        "lon": 79.4912,
        "price_estimate": 1200.0,
        "category": "spiritual"
    },
    {
        "name": "Rishikesh Laxman Jhula",
        "description": "Laxman Jhula is a famous iron suspension bridge across the Ganges river in Rishikesh, Uttarakhand, offering views of temples, ashrams, and spiritual assemblies. It is a hub for yoga, rafting, and adventure.",
        "lat": 30.1244,
        "lon": 78.3139,
        "price_estimate": 100.0,
        "category": "adventure"
    },
    {
        "name": "Valley of Flowers National Park",
        "description": "Valley of Flowers is an Indian national park located in North Chamoli, in the state of Uttarakhand and is known for its meadows of endemic alpine flowers and the variety of flora. World Heritage Site.",
        "lat": 30.7280,
        "lon": 79.6053,
        "price_estimate": 500.0,
        "category": "nature"
    },
    {
        "name": "Nainital Lake",
        "description": "Naini Lake is a natural freshwater body, situated amidst the township of Nainital in Uttarakhand. Boating, scenic lake views, and mall road strolls make it a popular leisure destination.",
        "lat": 29.3919,
        "lon": 79.4547,
        "price_estimate": 300.0,
        "category": "leisure"
    },
    {
        "name": "Mussoorie Mall Road",
        "description": "Mall Road in Mussoorie is a bustling colonial-style shopping street offering panoramic views of the Doon Valley, local shops, cafes, and scenic walks. Nestled in the Queen of Hills.",
        "lat": 30.4599,
        "lon": 78.0664,
        "price_estimate": 400.0,
        "category": "leisure"
    },
    {
        "name": "Har Ki Pauri Haridwar",
        "description": "Har Ki Pauri is a famous ghat on the banks of the Ganges in Haridwar, Uttarakhand. It is the focal point of the spiritual Ganga Aarti where thousands of devotees gather at sunset.",
        "lat": 29.9560,
        "lon": 78.1700,
        "price_estimate": 50.0,
        "category": "spiritual"
    },
    {
        "name": "Auli Skiing Resort",
        "description": "Auli is a Himalayan ski resort and hill station in the north Indian state of Uttarakhand. It is surrounded by coniferous and oak forests, plus the Nanda Devi and Nar Parvat mountains.",
        "lat": 30.5284,
        "lon": 79.5670,
        "price_estimate": 2500.0,
        "category": "adventure"
    },
    {
        "name": "Robber's Cave Dehradun",
        "description": "Robber's Cave (locally Guchhupani) is a river cave formation located near Dehradun, Uttarakhand, where water flows out of a narrow gorge, offering a unique ankle-deep walking experience.",
        "lat": 30.3752,
        "lon": 78.0612,
        "price_estimate": 150.0,
        "category": "adventure"
    },
    {
        "name": "Tungnath Chopta Temple",
        "description": "Tungnath is one of the highest Shiva temples in the world and is the highest of the five Panch Kedar temples, located in the Rudraprayag district, Chopta, Uttarakhand, reached via a scenic trek.",
        "lat": 30.4885,
        "lon": 79.2155,
        "price_estimate": 800.0,
        "category": "spiritual"
    },
    {
        "name": "Jim Corbett National Park",
        "description": "Jim Corbett National Park is a forested wildlife sanctuary in northern India's Uttarakhand state. Rich in flora and fauna, it is famous for its Bengal tigers, leopards, and elephant safaris.",
        "lat": 29.5300,
        "lon": 78.7747,
        "price_estimate": 3500.0,
        "category": "nature"
    },
    {
        "name": "Ranikhet Meadows",
        "description": "Ranikhet is a hill station in Almora district of Uttarakhand. It features scenic pine forests, majestic views of the Himalayas, expansive golf courses, and quiet, serene nature trails.",
        "lat": 29.6434,
        "lon": 79.4322,
        "price_estimate": 200.0,
        "category": "leisure"
    },
    {
        "name": "Hemkund Sahib",
        "description": "Gurudwara Shri Hemkund Sahib Ji is a Sikh place of worship and pilgrimage site in Chamoli district, Uttarakhand, situated at an altitude of 4,632 meters in the Himalayas near a glacial lake.",
        "lat": 30.6997,
        "lon": 79.6200,
        "price_estimate": 1000.0,
        "category": "spiritual"
    },
    {
        "name": "Kempty Falls Mussoorie",
        "description": "Kempty Falls is a waterfall in Ram Gaon and south of Kempty, in the Tehri Garhwal District of Uttarakhand. It is a famous tourist spot for bathing, recreation, and family picnics.",
        "lat": 30.4842,
        "lon": 78.0264,
        "price_estimate": 150.0,
        "category": "leisure"
    },
    {
        "name": "Beatles Ashram Rishikesh",
        "description": "Chaurasi Kutia is an ashram close to Rishikesh, Uttarakhand, where the Beatles studied transcendental meditation under Maharishi Mahesh Yogi, now a peaceful wall-art exhibition center.",
        "lat": 30.1190,
        "lon": 78.3222,
        "price_estimate": 250.0,
        "category": "nature"
    }
]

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
    
    collection_name = "uttarakhand_tourism"
    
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
