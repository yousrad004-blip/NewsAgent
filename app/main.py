"""Web app: shows the latest headlines and a health check for Railway."""
import asyncio
import logging
import os
from contextlib import asynccontextmanager
from pathlib import Path

from fastapi import FastAPI, Request
from fastapi.responses import HTMLResponse, JSONResponse
from fastapi.templating import Jinja2Templates

from db.database import connect, init_db

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s %(message)s")
log = logging.getLogger("newsagent")
templates = Jinja2Templates(directory=str(Path(__file__).resolve().parent.parent / "templates"))
state = {"db": "not checked"}


async def ingest_loop(minutes: int) -> None:
    """Fetch news on start-up, then every `minutes` minutes, inside the web service."""
    from agent import ingest
    while True:
        try:
            stats = await asyncio.to_thread(ingest.run)
            log.info("Ingest finished: %s", stats)
        except Exception:
            log.exception("Ingest failed")
        await asyncio.sleep(minutes * 60)


@asynccontextmanager
async def lifespan(_: FastAPI):
    task = None
    try:
        state["db"] = await asyncio.to_thread(init_db)
        log.info("Database: %s", state["db"])
        minutes = int(os.environ.get("INGEST_INTERVAL_MINUTES", "60"))
        if minutes > 0:
            task = asyncio.create_task(ingest_loop(minutes))
    except Exception as exc:  # keep the site up so the error is visible
        state["db"] = f"error: {exc}"
        log.exception("Database setup failed")
    yield
    if task:
        task.cancel()


app = FastAPI(title="News Agent", lifespan=lifespan)


@app.get("/healthz")
def healthz():
    try:
        with connect() as conn:
            conn.execute("SELECT 1")
        return {"status": "ok", "database": "connected"}
    except Exception:
        return JSONResponse({"status": "degraded", "database": "unreachable"}, status_code=200)


@app.get("/", response_class=HTMLResponse)
def home(request: Request):
    articles, error = [], None
    try:
        with connect() as conn:
            articles = conn.execute(
                """SELECT a.title, a.url, a.excerpt, a.published_at, s.name
                   FROM articles a JOIN sources s ON s.id = a.source_id
                   ORDER BY a.published_at DESC NULLS LAST, a.fetched_at DESC LIMIT 50"""
            ).fetchall()
    except Exception as exc:
        error = str(exc).splitlines()[0]
    return templates.TemplateResponse(
        request, "index.html", {"articles": articles, "error": error, "db": state["db"]}
    )
