"""Fetch RSS feeds and store new articles."""
import hashlib
import html
import logging
import re
from datetime import datetime, timezone

import feedparser
import httpx

from agent.sources import DEFAULT_FEEDS
from db.database import connect

log = logging.getLogger(__name__)
USER_AGENT = "NewsAgentBot/0.1 (+https://github.com/yousrad004-blip/NewsAgent)"


def clean_text(value: str, limit: int = 600) -> str:
    text = re.sub(r"<[^>]+>", " ", value or "")
    text = re.sub(r"\s+", " ", html.unescape(text)).strip()
    return text[:limit]


def url_hash(url: str) -> str:
    return hashlib.sha256(url.strip().split("#")[0].encode()).hexdigest()


def parse_date(entry) -> datetime | None:
    parsed = entry.get("published_parsed") or entry.get("updated_parsed")
    return datetime(*parsed[:6], tzinfo=timezone.utc) if parsed else None


def seed_sources(conn) -> None:
    for name, url in DEFAULT_FEEDS:
        conn.execute(
            "INSERT INTO sources (name, type, url) VALUES (%s, 'rss', %s) ON CONFLICT (url) DO NOTHING",
            (name, url),
        )


def run() -> dict:
    stats = {"sources_fetched": 0, "articles_new": 0, "errors": 0}
    with connect() as conn:
        seed_sources(conn)
        run_id = conn.execute("INSERT INTO agent_runs (kind) VALUES ('ingest') RETURNING id").fetchone()[0]
        conn.commit()
        sources = conn.execute("SELECT id, name, url FROM sources WHERE is_active AND type = 'rss'").fetchall()
        with httpx.Client(timeout=20, follow_redirects=True, headers={"User-Agent": USER_AGENT}) as client:
            for source_id, name, url in sources:
                try:
                    resp = client.get(url)
                    resp.raise_for_status()
                    feed = feedparser.parse(resp.content)
                    for entry in feed.entries[:50]:
                        link = entry.get("link")
                        title = clean_text(entry.get("title", ""), 500)
                        if not link or not title:
                            continue
                        cur = conn.execute(
                            """INSERT INTO articles (source_id, url, url_hash, title, excerpt, published_at)
                               VALUES (%s, %s, %s, %s, %s, %s) ON CONFLICT (url_hash) DO NOTHING""",
                            (source_id, link, url_hash(link), title,
                             clean_text(entry.get("summary", "")), parse_date(entry)),
                        )
                        stats["articles_new"] += cur.rowcount
                    conn.execute(
                        "UPDATE sources SET last_fetched_at = now(), last_error = NULL, consecutive_failures = 0 WHERE id = %s",
                        (source_id,),
                    )
                    stats["sources_fetched"] += 1
                except Exception as exc:  # one bad feed should not stop the run
                    stats["errors"] += 1
                    log.warning("Feed failed: %s (%s)", name, exc)
                    conn.execute(
                        "UPDATE sources SET last_error = %s, consecutive_failures = consecutive_failures + 1 WHERE id = %s",
                        (str(exc)[:500], source_id),
                    )
                conn.commit()
        status = "succeeded" if stats["errors"] == 0 else ("partial" if stats["sources_fetched"] else "failed")
        conn.execute(
            """UPDATE agent_runs SET status = %s, finished_at = now(), sources_fetched = %s, articles_new = %s
               WHERE id = %s""",
            (status, stats["sources_fetched"], stats["articles_new"], run_id),
        )
        conn.commit()
    return stats
