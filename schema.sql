-- =====================================================================
-- AI News Agent — PostgreSQL schema (v0.1 draft, 2026-12-16)
-- Target: Railway PostgreSQL 16 with pgvector.
-- ASSUMPTION: embeddings are 1024-dimensional; change VECTOR(1024) to
-- match the embedding model you pick.
-- =====================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;   -- gen_random_uuid()
CREATE EXTENSION IF NOT EXISTS vector;     -- pgvector
CREATE EXTENSION IF NOT EXISTS citext;     -- case-insensitive email

-- ---------- Enums ----------
CREATE TYPE user_role        AS ENUM ('user', 'admin');
CREATE TYPE source_type      AS ENUM ('rss', 'news_api', 'website');
CREATE TYPE delivery_channel AS ENUM ('email', 'telegram', 'slack', 'web');
CREATE TYPE digest_frequency AS ENUM ('daily', 'weekdays', 'weekly');
CREATE TYPE run_status       AS ENUM ('running', 'succeeded', 'failed', 'partial');
CREATE TYPE run_kind         AS ENUM ('ingest', 'summarise', 'digest', 'retention');
CREATE TYPE delivery_status  AS ENUM ('queued', 'sent', 'failed', 'bounced');
CREATE TYPE feedback_kind    AS ENUM ('up', 'down', 'save', 'hide', 'report', 'click');

-- ---------- Helper: updated_at trigger ----------
CREATE OR REPLACE FUNCTION set_updated_at() RETURNS trigger AS $$
BEGIN NEW.updated_at = now(); RETURN NEW; END;
$$ LANGUAGE plpgsql;

-- ---------- Users & auth ----------
CREATE TABLE users (
    id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    email          CITEXT NOT NULL UNIQUE,
    display_name   TEXT,
    password_hash  TEXT,                         -- NULL when using magic links only
    role           user_role NOT NULL DEFAULT 'user',
    timezone       TEXT NOT NULL DEFAULT 'UTC',
    language       TEXT NOT NULL DEFAULT 'en',
    email_verified_at TIMESTAMPTZ,
    last_login_at  TIMESTAMPTZ,
    created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at     TIMESTAMPTZ
);
CREATE TRIGGER trg_users_updated BEFORE UPDATE ON users
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TABLE auth_tokens (                       -- magic links, email verify, password reset
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id     UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    token_hash  TEXT NOT NULL UNIQUE,            -- store SHA-256 of token, never raw
    purpose     TEXT NOT NULL CHECK (purpose IN ('login', 'verify_email', 'reset_password')),
    expires_at  TIMESTAMPTZ NOT NULL,
    used_at     TIMESTAMPTZ,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_auth_tokens_user ON auth_tokens(user_id);

CREATE TABLE sessions (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id     UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    token_hash  TEXT NOT NULL UNIQUE,
    user_agent  TEXT,
    ip_address  INET,
    expires_at  TIMESTAMPTZ NOT NULL,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_sessions_user ON sessions(user_id);

-- ---------- Topics & preferences ----------
CREATE TABLE topics (
    id          SERIAL PRIMARY KEY,
    slug        TEXT NOT NULL UNIQUE,            -- 'ai', 'business', ...
    name        TEXT NOT NULL,
    description TEXT,
    is_default  BOOLEAN NOT NULL DEFAULT false,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE user_topics (
    user_id   UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    topic_id  INT  NOT NULL REFERENCES topics(id) ON DELETE CASCADE,
    weight    REAL NOT NULL DEFAULT 1.0 CHECK (weight BETWEEN 0 AND 5),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (user_id, topic_id)
);

CREATE TABLE user_keywords (
    id        BIGSERIAL PRIMARY KEY,
    user_id   UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    keyword   TEXT NOT NULL,
    is_exclude BOOLEAN NOT NULL DEFAULT false,   -- true = mute this keyword
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (user_id, keyword)
);

CREATE TABLE delivery_preferences (
    user_id      UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    channel      delivery_channel NOT NULL DEFAULT 'email',
    channel_target TEXT,                         -- e.g. Telegram chat id, Slack webhook ref (not secret)
    frequency    digest_frequency NOT NULL DEFAULT 'daily',
    send_time    TIME NOT NULL DEFAULT '07:30',  -- in user's timezone
    max_stories  SMALLINT NOT NULL DEFAULT 10 CHECK (max_stories BETWEEN 1 AND 50),
    is_enabled   BOOLEAN NOT NULL DEFAULT true,
    unsubscribe_token TEXT NOT NULL UNIQUE DEFAULT encode(gen_random_bytes(24), 'hex'),
    last_sent_at TIMESTAMPTZ,
    updated_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE TRIGGER trg_delivery_prefs_updated BEFORE UPDATE ON delivery_preferences
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- ---------- Sources ----------
CREATE TABLE sources (
    id             SERIAL PRIMARY KEY,
    name           TEXT NOT NULL,
    type           source_type NOT NULL,
    url            TEXT NOT NULL UNIQUE,
    homepage_url   TEXT,
    language       TEXT DEFAULT 'en',
    country        TEXT,
    reliability_weight REAL NOT NULL DEFAULT 1.0,
    is_active      BOOLEAN NOT NULL DEFAULT true,
    added_by       UUID REFERENCES users(id) ON DELETE SET NULL,  -- NULL = system default
    fetch_interval_minutes INT NOT NULL DEFAULT 60,
    etag           TEXT,
    last_modified  TEXT,
    last_fetched_at TIMESTAMPTZ,
    last_error     TEXT,
    consecutive_failures INT NOT NULL DEFAULT 0,
    created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE TRIGGER trg_sources_updated BEFORE UPDATE ON sources
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TABLE user_sources (                      -- follow or block specific sources
    user_id   UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    source_id INT  NOT NULL REFERENCES sources(id) ON DELETE CASCADE,
    is_blocked BOOLEAN NOT NULL DEFAULT false,
    PRIMARY KEY (user_id, source_id)
);

-- ---------- Stories (clusters) & articles ----------
CREATE TABLE story_clusters (
    id             BIGSERIAL PRIMARY KEY,
    headline       TEXT NOT NULL,
    centroid       VECTOR(1024),
    first_seen_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    last_updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    article_count  INT NOT NULL DEFAULT 0,
    importance_score REAL NOT NULL DEFAULT 0
);
CREATE INDEX idx_clusters_last_updated ON story_clusters(last_updated_at DESC);
CREATE INDEX idx_clusters_centroid ON story_clusters USING hnsw (centroid vector_cosine_ops);

CREATE TABLE articles (
    id             BIGSERIAL PRIMARY KEY,
    source_id      INT NOT NULL REFERENCES sources(id) ON DELETE CASCADE,
    cluster_id     BIGINT REFERENCES story_clusters(id) ON DELETE SET NULL,
    url            TEXT NOT NULL,
    url_hash       TEXT NOT NULL UNIQUE,         -- sha256 of canonical URL
    title          TEXT NOT NULL,
    author         TEXT,
    excerpt        TEXT,                         -- short cleaned text used for summarising
    content_text   TEXT,                         -- optional; respect publisher terms
    language       TEXT,
    image_url      TEXT,
    published_at   TIMESTAMPTZ,
    fetched_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    embedding      VECTOR(1024)
);
CREATE INDEX idx_articles_cluster   ON articles(cluster_id);
CREATE INDEX idx_articles_source    ON articles(source_id);
CREATE INDEX idx_articles_published ON articles(published_at DESC);
CREATE INDEX idx_articles_embedding ON articles USING hnsw (embedding vector_cosine_ops);

CREATE TABLE cluster_topics (
    cluster_id BIGINT NOT NULL REFERENCES story_clusters(id) ON DELETE CASCADE,
    topic_id   INT    NOT NULL REFERENCES topics(id) ON DELETE CASCADE,
    confidence REAL NOT NULL DEFAULT 1.0,
    PRIMARY KEY (cluster_id, topic_id)
);
CREATE INDEX idx_cluster_topics_topic ON cluster_topics(topic_id);

CREATE TABLE summaries (
    id           BIGSERIAL PRIMARY KEY,
    cluster_id   BIGINT NOT NULL REFERENCES story_clusters(id) ON DELETE CASCADE,
    language     TEXT NOT NULL DEFAULT 'en',
    short_summary TEXT NOT NULL,                 -- 1-2 sentences for cards/email
    bullet_points JSONB NOT NULL DEFAULT '[]',   -- [{text, citation_article_ids:[...]}]
    why_it_matters TEXT,
    model        TEXT NOT NULL,
    prompt_version TEXT NOT NULL,
    input_tokens  INT,
    output_tokens INT,
    cost_usd      NUMERIC(10,6),
    is_current    BOOLEAN NOT NULL DEFAULT true,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX uq_summaries_current ON summaries(cluster_id, language) WHERE is_current;

-- ---------- Digests & delivery ----------
CREATE TABLE digests (
    id           BIGSERIAL PRIMARY KEY,
    user_id      UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    period_start TIMESTAMPTZ NOT NULL,
    period_end   TIMESTAMPTZ NOT NULL,
    created_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (user_id, period_start)
);

CREATE TABLE digest_items (
    digest_id  BIGINT NOT NULL REFERENCES digests(id) ON DELETE CASCADE,
    cluster_id BIGINT NOT NULL REFERENCES story_clusters(id) ON DELETE CASCADE,
    position   SMALLINT NOT NULL,
    score      REAL NOT NULL,
    PRIMARY KEY (digest_id, cluster_id)
);

CREATE TABLE digest_deliveries (
    id            BIGSERIAL PRIMARY KEY,
    digest_id     BIGINT NOT NULL REFERENCES digests(id) ON DELETE CASCADE,
    channel       delivery_channel NOT NULL,
    status        delivery_status NOT NULL DEFAULT 'queued',
    provider_message_id TEXT,
    error         TEXT,
    sent_at       TIMESTAMPTZ,
    opened_at     TIMESTAMPTZ,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_deliveries_digest ON digest_deliveries(digest_id);

-- ---------- Feedback ----------
CREATE TABLE feedback (
    id         BIGSERIAL PRIMARY KEY,
    user_id    UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    cluster_id BIGINT NOT NULL REFERENCES story_clusters(id) ON DELETE CASCADE,
    kind       feedback_kind NOT NULL,
    comment    TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_feedback_user ON feedback(user_id, created_at DESC);
CREATE INDEX idx_feedback_cluster ON feedback(cluster_id);
CREATE UNIQUE INDEX uq_feedback_vote ON feedback(user_id, cluster_id, kind)
    WHERE kind IN ('up', 'down', 'save', 'hide');

-- ---------- Agent operations ----------
CREATE TABLE agent_runs (
    id            BIGSERIAL PRIMARY KEY,
    kind          run_kind NOT NULL,
    status        run_status NOT NULL DEFAULT 'running',
    started_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
    finished_at   TIMESTAMPTZ,
    sources_fetched INT DEFAULT 0,
    articles_new  INT DEFAULT 0,
    clusters_new  INT DEFAULT 0,
    summaries_created INT DEFAULT 0,
    input_tokens  BIGINT DEFAULT 0,
    output_tokens BIGINT DEFAULT 0,
    cost_usd      NUMERIC(10,4) DEFAULT 0,
    error         TEXT,
    metadata      JSONB NOT NULL DEFAULT '{}'
);
CREATE INDEX idx_agent_runs_started ON agent_runs(started_at DESC);

CREATE TABLE llm_budget_daily (
    day        DATE PRIMARY KEY,
    spent_usd  NUMERIC(10,4) NOT NULL DEFAULT 0,
    limit_usd  NUMERIC(10,4) NOT NULL
);

CREATE TABLE audit_logs (
    id         BIGSERIAL PRIMARY KEY,
    actor_id   UUID REFERENCES users(id) ON DELETE SET NULL,
    action     TEXT NOT NULL,                    -- 'login', 'source.add', 'user.delete', ...
    target     TEXT,
    ip_address INET,
    details    JSONB NOT NULL DEFAULT '{}',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_audit_logs_actor ON audit_logs(actor_id, created_at DESC);

-- ---------- Seed data ----------
INSERT INTO topics (slug, name, is_default) VALUES
    ('ai', 'Artificial Intelligence', true),
    ('tech', 'Technology', true),
    ('business', 'Business', true),
    ('world', 'World News', true),
    ('science', 'Science', false),
    ('health', 'Health', false),
    ('sports', 'Sports', false),
    ('crypto', 'Crypto', false);

-- Retention (run daily from the 'retention' job):
-- DELETE FROM articles WHERE fetched_at < now() - interval '90 days';
-- DELETE FROM sessions WHERE expires_at < now();
-- DELETE FROM auth_tokens WHERE expires_at < now() - interval '1 day';
