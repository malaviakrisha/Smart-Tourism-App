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

# Define pan-India tourism destinations
TOURISM_DATA = [
    # ── UTTARAKHAND ───────────────────────────────────────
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
    },
    # ── KERALA ────────────────────────────────────────────
    {
        "name": "Alleppey Backwaters Kerala",
        "description": "Alleppey (Alappuzha) is famous for its serene backwaters, houseboat cruises, canals, beaches and lagoons. A jewel of Kerala, it is called 'Venice of the East'.",
        "lat": 9.4981,
        "lon": 76.3388,
        "price_estimate": 3500.0,
        "category": "leisure"
    },
    {
        "name": "Munnar Tea Gardens",
        "description": "Munnar in Kerala is a hill station famed for sprawling tea plantations, cool climate, misty valleys, and the rare Neelakurinji flowers that bloom once in 12 years.",
        "lat": 10.0889,
        "lon": 77.0595,
        "price_estimate": 800.0,
        "category": "nature"
    },
    {
        "name": "Kovalam Beach Kerala",
        "description": "Kovalam is a beach town in Thiruvananthapuram, Kerala, with three crescent beaches: Lighthouse Beach, Hawa Beach, and Samudra Beach. A popular Ayurvedic wellness destination.",
        "lat": 8.3988,
        "lon": 76.9785,
        "price_estimate": 500.0,
        "category": "leisure"
    },
    {
        "name": "Periyar Wildlife Sanctuary Thekkady",
        "description": "Periyar National Park in Thekkady, Kerala, is a wildlife sanctuary famous for elephant safaris, boat rides on Periyar Lake, and spotting tigers, bison, and exotic birds.",
        "lat": 9.5785,
        "lon": 77.1682,
        "price_estimate": 2000.0,
        "category": "nature"
    },
    {
        "name": "Fort Kochi",
        "description": "Fort Kochi is a historic port area in Kochi, Kerala, famous for its Chinese fishing nets, colonial architecture, spice markets, synagogues, and vibrant arts scene.",
        "lat": 9.9658,
        "lon": 76.2421,
        "price_estimate": 600.0,
        "category": "leisure"
    },
    {
        "name": "Varkala Cliff Beach Kerala",
        "description": "Varkala in Kerala features a dramatic clifftop overlooking the Arabian Sea with pristine beaches, Ayurvedic spas, and the sacred Papanasam Beach known for its mineral springs.",
        "lat": 8.7379,
        "lon": 76.7163,
        "price_estimate": 400.0,
        "category": "leisure"
    },
    # ── GOA ───────────────────────────────────────────────
    {
        "name": "Baga Beach Goa",
        "description": "Baga Beach in North Goa is a lively, popular stretch of shoreline famous for water sports, beach shacks, nightlife, and vibrant party scene on the Arabian Sea.",
        "lat": 15.5547,
        "lon": 73.7519,
        "price_estimate": 700.0,
        "category": "leisure"
    },
    {
        "name": "Basilica of Bom Jesus Old Goa",
        "description": "The Basilica of Bom Jesus in Old Goa is a UNESCO World Heritage Site and one of the most famous churches in India, housing the mortal remains of St. Francis Xavier.",
        "lat": 15.5009,
        "lon": 73.9116,
        "price_estimate": 100.0,
        "category": "spiritual"
    },
    {
        "name": "Dudhsagar Waterfalls Goa",
        "description": "Dudhsagar Falls is a four-tiered waterfall located on the Mandovi River on the Goa-Karnataka border, cascading from a height of over 310 meters through dense forest.",
        "lat": 15.3147,
        "lon": 74.3145,
        "price_estimate": 1500.0,
        "category": "adventure"
    },
    {
        "name": "Anjuna Flea Market Goa",
        "description": "The Anjuna flea market in North Goa is a legendary Wednesday market with stalls selling clothes, jewelry, handicrafts, and souvenirs, attracting tourists and backpackers worldwide.",
        "lat": 15.5741,
        "lon": 73.7404,
        "price_estimate": 300.0,
        "category": "leisure"
    },
    # ── RAJASTHAN ─────────────────────────────────────────
    {
        "name": "Amber Fort Jaipur",
        "description": "Amber Fort is a majestic hilltop fortress in Jaipur, Rajasthan, built from pale yellow and pink sandstone, famous for its artistic Hindu style architecture and elephant rides.",
        "lat": 26.9855,
        "lon": 75.8513,
        "price_estimate": 600.0,
        "category": "leisure"
    },
    {
        "name": "City Palace Udaipur",
        "description": "City Palace in Udaipur, Rajasthan, is a stunning palace complex on the eastern bank of Lake Pichola, featuring Rajput-Mughal architecture, museums, and panoramic lake views.",
        "lat": 24.5754,
        "lon": 73.6833,
        "price_estimate": 500.0,
        "category": "leisure"
    },
    {
        "name": "Mehrangarh Fort Jodhpur",
        "description": "Mehrangarh Fort is a massive fortress in Jodhpur, the Blue City of Rajasthan, towering 122 meters above the city, containing palaces with intricately carved panels and sweeping views.",
        "lat": 26.2980,
        "lon": 73.0185,
        "price_estimate": 700.0,
        "category": "leisure"
    },
    {
        "name": "Jaisalmer Desert Camp",
        "description": "Jaisalmer in Rajasthan is the Golden City and gateway to the Thar Desert, famous for camel safaris, sand dune camping, folk music performances, and the ornate Jaisalmer Fort.",
        "lat": 26.9157,
        "lon": 70.9083,
        "price_estimate": 3000.0,
        "category": "adventure"
    },
    {
        "name": "Pushkar Lake and Brahma Temple",
        "description": "Pushkar in Rajasthan is a sacred Hindu pilgrimage town on the shores of Pushkar Lake, home to one of the very few Brahma temples in the world, and host to the famous annual camel fair.",
        "lat": 26.4899,
        "lon": 74.5559,
        "price_estimate": 200.0,
        "category": "spiritual"
    },
    # ── MAHARASHTRA ───────────────────────────────────────
    {
        "name": "Gateway of India Mumbai",
        "description": "The Gateway of India is an iconic arch monument in Mumbai, built in the early 20th century on the waterfront of Apollo Bunder, overlooking the Arabian Sea. A symbol of colonial-era Mumbai.",
        "lat": 18.9217,
        "lon": 72.8347,
        "price_estimate": 100.0,
        "category": "leisure"
    },
    {
        "name": "Ajanta Ellora Caves Aurangabad",
        "description": "The Ajanta and Ellora Caves near Aurangabad, Maharashtra, are UNESCO World Heritage Sites featuring ancient rock-cut Buddhist, Hindu, and Jain monuments and cave paintings dating back to the 2nd century BC.",
        "lat": 20.5518,
        "lon": 75.7033,
        "price_estimate": 800.0,
        "category": "leisure"
    },
    {
        "name": "Lonavala Scenic Viewpoint",
        "description": "Lonavala is a scenic hill station in the Sahyadri mountains of Maharashtra, famous for its lush valleys, tiger's leap viewpoint, Bhushi Dam, chikki candy, and refreshing monsoon scenery.",
        "lat": 18.7481,
        "lon": 73.4072,
        "price_estimate": 400.0,
        "category": "nature"
    },
    # ── TAMIL NADU ────────────────────────────────────────
    {
        "name": "Meenakshi Temple Madurai",
        "description": "Meenakshi Amman Temple in Madurai is a historic Hindu temple dedicated to Meenakshi and Sundareswarar, with 14 gopurams (gateway towers) adorned with thousands of colorful sculptures.",
        "lat": 9.9195,
        "lon": 78.1193,
        "price_estimate": 200.0,
        "category": "spiritual"
    },
    {
        "name": "Marina Beach Chennai",
        "description": "Marina Beach in Chennai, Tamil Nadu, is one of the longest urban beaches in the world at 13 km, with golden sands, statues, street food stalls, and scenic views of the Bay of Bengal.",
        "lat": 13.0500,
        "lon": 80.2824,
        "price_estimate": 50.0,
        "category": "leisure"
    },
    {
        "name": "Ooty Nilgiri Hills",
        "description": "Ooty (Udhagamandalam) in Tamil Nadu is a Nilgiri hill station known for its tea gardens, Botanical Gardens, Doddabetta Peak, and the heritage Nilgiri Mountain Railway toy train.",
        "lat": 11.4102,
        "lon": 76.6950,
        "price_estimate": 700.0,
        "category": "nature"
    },
    # ── KARNATAKA ─────────────────────────────────────────
    {
        "name": "Mysore Palace",
        "description": "Mysore Palace is a historical palace in Mysore, Karnataka, the official residence of the Wadiyar dynasty and the seat of the Kingdom of Mysore. It is one of India's most visited tourist attractions.",
        "lat": 12.3052,
        "lon": 76.6552,
        "price_estimate": 400.0,
        "category": "leisure"
    },
    {
        "name": "Hampi Ruins Karnataka",
        "description": "Hampi is a UNESCO World Heritage Site in Karnataka featuring the ruins of Vijayanagara, the former capital of the Vijayanagara Empire, with ancient temples, bazaars, and boulder landscapes.",
        "lat": 15.3350,
        "lon": 76.4600,
        "price_estimate": 600.0,
        "category": "leisure"
    },
    {
        "name": "Coorg Coffee Estates Karnataka",
        "description": "Coorg (Kodagu) is a misty hill district in Karnataka known for its coffee and spice plantations, lush green forests, abbey falls, Nagarhole National Park, and Tibetan monasteries.",
        "lat": 12.3375,
        "lon": 75.8069,
        "price_estimate": 1500.0,
        "category": "nature"
    },
    # ── HIMACHAL PRADESH ──────────────────────────────────
    {
        "name": "Manali Solang Valley",
        "description": "Solang Valley near Manali, Himachal Pradesh, is a snow valley famous for skiing, zorbing, rope ways, and paragliding, surrounded by glaciers, snowfields, and Himalayan peaks.",
        "lat": 32.3190,
        "lon": 77.1490,
        "price_estimate": 2000.0,
        "category": "adventure"
    },
    {
        "name": "Shimla Mall Road",
        "description": "Mall Road in Shimla, the capital of Himachal Pradesh, is a colonial-era promenade offering panoramic views of the Himalayas, shopping, cafes, and the famous Gaiety Theatre.",
        "lat": 31.1048,
        "lon": 77.1734,
        "price_estimate": 300.0,
        "category": "leisure"
    },
    {
        "name": "Spiti Valley Monastery",
        "description": "Spiti Valley is a cold desert mountain valley in Himachal Pradesh, home to ancient Buddhist monasteries like Key Monastery, Tabo, and Dhankar at altitudes of 4000+ meters.",
        "lat": 32.2461,
        "lon": 78.0338,
        "price_estimate": 3000.0,
        "category": "spiritual"
    },
    # ── JAMMU AND KASHMIR ─────────────────────────────────
    {
        "name": "Dal Lake Srinagar",
        "description": "Dal Lake in Srinagar, Kashmir, is a stunning alpine lake famous for its floating gardens, shikaras (wooden boats), and iconic houseboats, surrounded by snow-capped Himalayan mountains.",
        "lat": 34.0836,
        "lon": 74.7972,
        "price_estimate": 1200.0,
        "category": "leisure"
    },
    {
        "name": "Gulmarg Gondola Ski Resort",
        "description": "Gulmarg in Kashmir is a premier ski destination in the Himalayas with the Gulmarg Gondola, one of the world's highest cable cars, surrounded by alpine meadows and snow slopes.",
        "lat": 34.0484,
        "lon": 74.3805,
        "price_estimate": 3000.0,
        "category": "adventure"
    },
    # ── WEST BENGAL & NORTHEAST ───────────────────────────
    {
        "name": "Darjeeling Tea Garden",
        "description": "Darjeeling is a hill station in West Bengal, famous for its Himalayan views, tea gardens producing the world-renowned Darjeeling tea, Tiger Hill sunrise, and the Darjeeling Himalayan Railway.",
        "lat": 27.0410,
        "lon": 88.2663,
        "price_estimate": 1000.0,
        "category": "nature"
    },
    {
        "name": "Kaziranga National Park Assam",
        "description": "Kaziranga National Park in Assam is a UNESCO World Heritage Site and one of the last areas in eastern India where the great Indian one-horned rhinoceros can be seen in the wild.",
        "lat": 26.5775,
        "lon": 93.1711,
        "price_estimate": 2500.0,
        "category": "nature"
    },
    # ── MADHYA PRADESH ────────────────────────────────────
    {
        "name": "Khajuraho Temples",
        "description": "Khajuraho Group of Monuments in Madhya Pradesh is a UNESCO World Heritage Site of medieval Hindu and Jain temples built by the Chandela dynasty, known for their stunning erotic sculptures.",
        "lat": 24.8318,
        "lon": 79.9199,
        "price_estimate": 500.0,
        "category": "leisure"
    },
    {
        "name": "Kanha Tiger Reserve",
        "description": "Kanha National Park in Madhya Pradesh is one of India's finest wildlife reserves and the inspiration for Rudyard Kipling's The Jungle Book, famous for Bengal tigers, barasinghas, and leopards.",
        "lat": 22.2697,
        "lon": 80.6100,
        "price_estimate": 3000.0,
        "category": "nature"
    },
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
