from agent.ingest import clean_text, url_hash
from db.database import _without_pgvector


def test_clean_text_strips_html():
    assert clean_text("<p>Hello &amp; <b>world</b></p>") == "Hello & world"


def test_url_hash_ignores_fragment():
    assert url_hash("https://x.com/a#top") == url_hash("https://x.com/a")


def test_schema_fallback_without_pgvector():
    sql = open("db/schema.sql").read()
    out = _without_pgvector(sql)
    assert "VECTOR(" not in out and "hnsw" not in out and "REAL[]" in out
