# Project Plan: AI News Agent on Railway

**Version:** 0.1 (draft) · **Date:** 2026-12-16

> Items marked **[ASSUMPTION]** are defaults; change them before development starts.

## 1. Scope

**In scope (MVP):** source ingestion (RSS + 1 news API), de-duplication, ranking by topic, LLM summaries with citations, web dashboard, daily email digest, user accounts, Railway deployment with CI.

**Out of scope (MVP):** mobile apps, Slack/Telegram bots, payments, team workspaces, multi-language translation.

## 2. Architecture

```
            ┌──────────────── Railway project ─────────────────┐
            │                                                   │
 Users ───► │  web (FastAPI + Jinja/HTMX or Next.js)            │
            │     │  REST API, auth, dashboard                  │
            │     ▼                                             │
            │  Postgres (+ pgvector) ◄──── worker (agent)        │
            │     ▲                         │  fetch → clean →   │
            │     │                         │  embed → cluster → │
            │  cron (hourly) ── triggers ──►│  rank → summarise  │
            │  cron (daily)  ── digests ───►│  → email           │
            └───────────────────────────────┼───────────────────┘
                                            ▼
                    News APIs / RSS · LLM API · Email provider
```

### Agent pipeline (one run)

1. **Fetch** active sources (respect ETag/Last-Modified, rate limits).
2. **Normalise** to `articles` (title, url, published_at, text excerpt, language).
3. **De-duplicate** by canonical URL hash, then embedding similarity (> 0.88) into `story_clusters`.
4. **Classify** clusters into topics (cheap model or keyword rules).
5. **Summarise** new/updated clusters once (strong model), store in `summaries` with source links.
6. **Rank** per user: topic match + keyword boost + recency + source weight + feedback.
7. **Deliver** digests at each user's scheduled time; log in `digest_deliveries`.
8. **Record** run stats and cost in `agent_runs`.

### Tech stack **[ASSUMPTION]**

| Layer | Choice |
|-------|--------|
| Language | Python 3.12 |
| Web/API | FastAPI, SQLAlchemy 2, Alembic migrations |
| Frontend | Server-rendered Jinja + HTMX + Tailwind (simple), or Next.js later |
| Agent | Python worker; Anthropic SDK; `feedparser`, `httpx`, `trafilatura` |
| DB | Railway PostgreSQL 16 + `pgvector` |
| Scheduling | Railway Cron services (`0 * * * *` ingest, `*/15 * * * *` digest dispatcher) |
| Email | Resend or Postmark |
| CI/CD | GitHub Actions (lint, tests) → Railway auto-deploy from `main` |
| Monitoring | Railway logs + Sentry; health endpoint `/healthz` |

## 3. Repository layout

```
news-agent/
├── app/            # FastAPI web + API
├── agent/          # pipeline steps: fetch, dedupe, summarise, rank, deliver
├── db/             # models, Alembic migrations, schema.sql
├── templates/      # dashboard + email templates
├── tests/
├── Dockerfile / railway.json
├── .env.example
└── SECURITY.md
```

## 4. Railway deployment

1. Create a Railway project; connect the GitHub repo.
2. Add **PostgreSQL** plugin; run `CREATE EXTENSION vector;` then migrations.
3. Services from the same repo, different start commands:
   - `web`: `uvicorn app.main:app --host 0.0.0.0 --port $PORT`
   - `ingest-cron`: `python -m agent.run ingest` (cron schedule `0 * * * *`)
   - `digest-cron`: `python -m agent.run digest` (cron schedule `*/15 * * * *`)
4. Set variables (shared): `DATABASE_URL` (reference `${{Postgres.DATABASE_URL}}`), `ANTHROPIC_API_KEY`, `NEWS_API_KEY`, `EMAIL_API_KEY`, `SECRET_KEY`, `LLM_DAILY_BUDGET_USD`, `SENTRY_DSN`.
5. Add a custom domain to `web`; Railway provides HTTPS.
6. Enable PR preview environments for testing.

## 5. Timeline (6 weeks, 1 developer) **[ASSUMPTION]**

| Week | Milestone | Deliverables |
|------|-----------|-------------|
| 1 | Foundations | Repo, CI, Railway project, Postgres, schema + migrations, `/healthz` deployed |
| 2 | Ingestion | RSS + news API fetchers, normalisation, URL de-dup, ingest cron live |
| 3 | Intelligence | Embeddings, clustering, topic classification, summaries with citations, cost logging |
| 4 | Web app | Auth, onboarding (topics/sources), dashboard feed, story detail, feedback |
| 5 | Delivery | Email digest template, scheduler, unsubscribe, settings page |
| 6 | Hardening | Security review, rate limits, eval set for summaries, monitoring, beta launch |

## 6. Task backlog (MVP)

- [ ] Set up repo, linting (ruff), tests (pytest), GitHub Actions
- [ ] Railway project, Postgres, env vars, deploy web service
- [ ] Apply `schema.sql` / Alembic baseline
- [ ] Source model + admin seeding of default feeds
- [ ] Fetcher with retries, timeouts, ETag caching
- [ ] Article extraction and cleaning
- [ ] Embedding + clustering job
- [ ] LLM summary prompt with strict "use only provided text" rule and JSON output
- [ ] LLM daily budget guard
- [ ] Ranking function + tests
- [ ] Auth (email magic link or password + hashing)
- [ ] Onboarding flow, dashboard, story page, settings
- [ ] Digest email + one-click unsubscribe
- [ ] Feedback (👍/👎, save, hide source)
- [ ] Sentry, structured logs, run stats page
- [ ] Data retention job (delete old articles)

## 7. Testing and quality

- Unit tests for parsers, de-dup, ranking.
- Golden-set eval: 30 articles with reference summaries; check factual consistency and citation presence before changing prompts/models.
- Staging environment on Railway before production.

## 8. Roles

| Role | Owner |
|------|-------|
| Product owner | youssra |
| Development | youssra (with Claude) |
| Reviewer / testers | Beta users |

## 9. Risks to the schedule

LLM prompt tuning taking longer than planned; source parsing edge cases; email deliverability (set up SPF/DKIM early).

## 10. Definition of done (MVP)

A new user can sign up, pick topics, see a ranked feed of cited summaries updated hourly, and receive a daily email digest; the system runs unattended on Railway for 7 days with > 99% successful runs and LLM cost within budget.
