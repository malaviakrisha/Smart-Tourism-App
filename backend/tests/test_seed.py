from unittest.mock import Mock

import pytest

from app.core.config import settings
from app.services import embeddings
from scripts import seed_qdrant


@pytest.fixture
def configured_seed(monkeypatch):
    for key in ("QDRANT_HOST", "QDRANT_API_KEY", "GEMINI_API_KEY"):
        monkeypatch.setattr(settings, key, "sample")
    client = Mock()
    client.get_collections.return_value.collections = []
    client.create_collection.return_value = True
    monkeypatch.setattr(seed_qdrant, "QdrantClient", Mock(return_value=client))
    return client


@pytest.mark.parametrize("arguments", [[], ["--dry-run"]])
def test_dry_run_previews_without_network(monkeypatch, capsys, arguments):
    stop = Mock(side_effect=AssertionError("A dry run must not contact clouds"))
    monkeypatch.setattr(seed_qdrant, "QdrantClient", stop)
    monkeypatch.setattr(seed_qdrant, "get_document_embedding", stop)
    seed_qdrant.main(arguments)
    report = capsys.readouterr().out
    assert embeddings.QDRANT_COLLECTION in report and "48 existing" in report
    stop.assert_not_called()


def test_existing_target_refuses_apply_before_embedding(monkeypatch, configured_seed):
    client = configured_seed
    item = Mock()
    item.name = embeddings.QDRANT_COLLECTION
    client.get_collections.return_value.collections = [item]
    embed = Mock(side_effect=AssertionError("Should not embed"))
    monkeypatch.setattr(seed_qdrant, "get_document_embedding", embed)
    with pytest.raises(SystemExit, match="already exists"):
        seed_qdrant.main(["--apply"])
    embed.assert_not_called()
    client.delete_collection.assert_not_called()
    client.create_collection.assert_not_called()
    client.upsert.assert_not_called()


def test_invalid_vector_aborts_before_writes(monkeypatch, configured_seed):
    client = configured_seed
    monkeypatch.setattr(seed_qdrant, "get_document_embedding", Mock(return_value=[1.0]))
    with pytest.raises(SystemExit, match="did not finish"):
        seed_qdrant.main(["--apply"])
    client.create_collection.assert_not_called()
    client.upsert.assert_not_called()
    client.delete_collection.assert_not_called()


def test_creation_conflict_never_upserts(monkeypatch, configured_seed):
    client = configured_seed
    client.create_collection.side_effect = RuntimeError("Collection already exists")
    monkeypatch.setattr(seed_qdrant, "get_document_embedding", Mock(return_value=[0.1] * 768))
    with pytest.raises(SystemExit, match="did not finish"):
        seed_qdrant.main(["--apply"])
    client.upsert.assert_not_called()
    client.delete_collection.assert_not_called()


def test_same_embedding_version_and_dimensions_for_seed_and_query(monkeypatch):
    monkeypatch.setattr(settings, "GEMINI_API_KEY", "sample")
    post = Mock()
    post.return_value.json.return_value = {"embedding": {"values": [0.1] * 768}}
    monkeypatch.setattr(embeddings.httpx, "post", post)
    assert len(embeddings.get_document_embedding("Kerala destination")) == 768
    assert len(embeddings.get_query_embedding("Kerala")) == 768
    pairs = post.call_args_list
    assert len(pairs) == 2 and all(embeddings.EMBEDDING_MODEL in c.args[0] for c in pairs)
    assert all(c.kwargs["json"]["output_dimensionality"] == 768 for c in pairs)
    assert pairs[0].kwargs["json"]["content"]["parts"][0]["text"].startswith("title:")
    assert pairs[1].kwargs["json"]["content"]["parts"][0]["text"].startswith("task: search result")
    assert all("sample" not in c.args[0] for c in pairs)


def test_first_seed_then_refusal_in_memory(monkeypatch):
    """Exercise the pinned Qdrant API against local memory, not a service."""
    client = seed_qdrant.QdrantClient(":memory:")
    for key in ("QDRANT_HOST", "QDRANT_API_KEY", "GEMINI_API_KEY"):
        monkeypatch.setattr(settings, key, "fixture")
    monkeypatch.setattr(seed_qdrant, "QdrantClient", Mock(return_value=client))
    embed = Mock(return_value=[0.1] * embeddings.EMBEDDING_DIMENSIONS)
    monkeypatch.setattr(seed_qdrant, "get_document_embedding", embed)
    try:
        seed_qdrant.main(["--apply"])
        assert client.count(embeddings.QDRANT_COLLECTION, exact=True).count == 48
        assert embed.call_count == 48
        with pytest.raises(SystemExit, match="already exists"):
            seed_qdrant.main(["--apply"])
        assert client.count(embeddings.QDRANT_COLLECTION, exact=True).count == 48
        assert embed.call_count == 48
    finally:
        client.close()
