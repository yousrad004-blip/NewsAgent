"""Database connection and first-run setup."""
import logging
import os
import re
from pathlib import Path

import psycopg

log = logging.getLogger(__name__)
SCHEMA_FILE = Path(__file__).with_name("schema.sql")


def database_url() -> str:
    url = os.environ.get("DATABASE_URL", "")
    if not url:
        raise RuntimeError("DATABASE_URL is not set. On Railway, add it as a reference to your Postgres service.")
    return url


def connect() -> psycopg.Connection:
    return psycopg.connect(database_url(), connect_timeout=10)


def _without_pgvector(sql: str) -> str:
    """Fallback for a Postgres without pgvector: keep embeddings as REAL[] and skip vector indexes."""
    sql = sql.replace("CREATE EXTENSION IF NOT EXISTS vector;", "")
    sql = re.sub(r"VECTOR\(\d+\)", "REAL[]", sql)
    sql = re.sub(r"^CREATE INDEX [^;]*USING hnsw[^;]*;\s*$", "", sql, flags=re.M)
    return sql


def init_db() -> str:
    """Create tables on first run. Returns a short status string. Safe to call on every start."""
    with connect() as conn:
        exists = conn.execute("SELECT to_regclass('public.topics') IS NOT NULL").fetchone()[0]
        if exists:
            return "already set up"
        sql = SCHEMA_FILE.read_text()
        try:
            conn.execute("CREATE EXTENSION IF NOT EXISTS vector")
            conn.commit()
            mode = "with pgvector"
        except psycopg.Error:
            conn.rollback()
            sql = _without_pgvector(sql)
            mode = "without pgvector (vector search disabled)"
        conn.execute(sql)
        conn.commit()
        log.info("Database created %s", mode)
        return f"created {mode}"
