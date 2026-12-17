"""Preview the optional index by default. The app never calls this setup job."""
import argparse
import sys
import uuid
from pathlib import Path

from qdrant_client import QdrantClient
from qdrant_client.http import models

# Support python scripts/seed_qdrant.py from backend/ as well as module imports.
if __package__ in (None, ""):
    sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from app.core.config import settings
from app.services.catalogue import TOURISM_DATA
from app.services.embeddings import (
    EMBEDDING_DIMENSIONS,
    EMBEDDING_MODEL,
    QDRANT_COLLECTION,
    get_document_embedding,
    validate_vector,
)


def describe_plan():
    print(f"Target: a new {QDRANT_COLLECTION} collection, if absent.")
    print(f"Model: {EMBEDDING_MODEL}, {EMBEDDING_DIMENSIONS} dimensions, cosine.")
    print(f"Would embed and index {len(TOURISM_DATA)} existing catalogue entries.")
    print("Existing collections would not be modified or deleted.")
    print("Dry run cannot check whether the remote target already exists.")


def seed_new_collection():
    if not (settings.QDRANT_HOST and settings.QDRANT_API_KEY and settings.GEMINI_API_KEY):
        raise SystemExit("An explicit setup requires configured Qdrant and Gemini credentials.")
    client = QdrantClient(url=settings.QDRANT_HOST, api_key=settings.QDRANT_API_KEY, timeout=3)
    if any(c.name == QDRANT_COLLECTION for c in client.get_collections().collections):
        raise SystemExit("Target already exists. Nothing changed.")

    # Prepare every vector before the first write, so errors or exhausted
    # free quota on embeddings cannot leave behind a partially populated index.
    points = []
    for item in TOURISM_DATA:
        text = f"{item['name']}, {item['region']}. {item['description']} Category: {item['category']}."
        points.append(models.PointStruct(
            id=str(uuid.uuid5(uuid.NAMESPACE_URL, f"{QDRANT_COLLECTION}/{item['name']}")),
            vector=validate_vector(get_document_embedding(text)),
            payload=item,
        ))

    # Use create (never recreate). Collection creation is the last conflict
    # check if the target appeared during embeddings; refuse on any conflict.
    created = client.create_collection(
        collection_name=QDRANT_COLLECTION,
        vectors_config=models.VectorParams(size=EMBEDDING_DIMENSIONS, distance=models.Distance.COSINE),
    )
    if created is not True:
        raise SystemExit("Could not create a new collection. No points written.")
    client.upsert(collection_name=QDRANT_COLLECTION, points=points, wait=True)
    print(f"Indexed {len(points)} catalogue entries in {QDRANT_COLLECTION}.")


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument("--dry-run", action="store_true", help="Show the plan offline (default).")
    modes.add_argument("--apply", action="store_true", help="Run setup against an approved free-tier project.")
    args = parser.parse_args(argv)
    if args.apply:
        try:
            seed_new_collection()
        except SystemExit:
            raise
        except Exception:
            raise SystemExit(
                "Setup did not finish. No existing data was replaced. Before retrying, "
                "check whether an empty collection was created."
            ) from None
    else:
        describe_plan()


if __name__ == "__main__":
    main()
