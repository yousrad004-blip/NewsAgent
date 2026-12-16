# News Agent: Planning Pack (v0.1)

First-draft planning documents for an AI news agent deployed on Railway.

| File | What it covers |
|------|----------------|
| `BUSINESS_REVIEW.md` | Problem, users, value, market, costs, risks, KPIs |
| `PROJECT_PLAN.md` | Architecture, phases, milestones, tasks, Railway deployment |
| `UI_UX_DESIGN.md` | User journeys, screens, wireframes, design system |
| `SECURITY.md` | Threat model, secrets, auth, LLM safety, reporting policy |
| `db/schema.sql` | PostgreSQL schema for users, sources, articles, summaries, digests |

## Assumptions used throughout (please confirm or change)

These were not specified, so sensible defaults were chosen. Each is marked **[ASSUMPTION]** where it matters.

1. **Language/stack:** Python 3.12, FastAPI for the web/API, a worker process for the agent.
2. **LLM:** Anthropic Claude API (model configurable via env var), with a cheaper model for classification and a stronger one for summaries.
3. **Database:** PostgreSQL provisioned on Railway (with `pgvector` for de-duplication).
4. **Scheduling:** Railway Cron service running the agent every hour; digests sent daily at the user's chosen time.
5. **Sources:** RSS/Atom feeds plus a news API (e.g. NewsAPI, GNews); no scraping of paywalled sites.
6. **Topics:** User-chosen (e.g. AI, tech, business, world news).
7. **Delivery:** Web dashboard plus email digest; Telegram/Slack as phase-2 options.
8. **Audience:** Individuals and small teams first (B2C/prosumer), team plans later.

## Running the app (milestone 1)

A small first version is included: it fetches headlines from a few RSS feeds every hour, stores them in Postgres, and shows them on a web page.

- `app/main.py`: web page (`/`) and health check (`/healthz`). On start-up it creates the database tables from `db/schema.sql` (only the first time) and starts the hourly fetch.
- `agent/ingest.py`: fetches the feeds listed in `agent/sources.py`.
- Run locally: `pip install -r requirements.txt`, set `DATABASE_URL`, then `uvicorn app.main:app --reload`.
- Run one fetch by hand: `python -m agent.run ingest`.

### Deploy on Railway

1. In Railway, click **New Project → Deploy from GitHub repo** and pick this repo. Railway reads `railway.json` and starts the web service.
2. In the same project, click **+ Create → Database → PostgreSQL**. (For vector search later, use the pgvector template instead; the app works with plain Postgres too.)
3. Open the web service → **Variables** → **New Variable**: name `DATABASE_URL`, value `${{Postgres.DATABASE_URL}}`. Railway redeploys.
4. Open the web service → **Settings → Networking → Generate Domain** to get a public link.

Optional variable: `INGEST_INTERVAL_MINUTES` (default `60`, `0` turns the hourly fetch off).
