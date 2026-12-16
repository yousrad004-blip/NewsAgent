# Business Review: AI News Agent

**Version:** 0.1 (draft) · **Date:** 2026-12-16 · **Status:** For review

> Items marked **[ASSUMPTION]** are defaults chosen without input and should be confirmed.

## 1. Executive summary

The News Agent is an AI service that collects news from trusted sources, removes duplicates, ranks stories by relevance to each user's interests, and delivers short, cited summaries through a web dashboard and a daily email digest. It runs on Railway as a small set of services (web app, agent worker, cron, Postgres), which keeps hosting cost low and deployment simple.

The goal of v1 is to save a busy reader 30+ minutes a day by replacing many feeds and newsletters with one personalised, trustworthy briefing.

## 2. Problem

- People follow news across many sites, newsletters and social feeds. It is time-consuming and repetitive (the same story appears 10 times).
- Generic newsletters are not personalised; social feeds are noisy and algorithm-driven.
- Professionals (founders, analysts, marketers) need to track specific topics and competitors but lack time to read everything.

## 3. Solution

| Capability | Description |
|-----------|-------------|
| Collect | Pull articles hourly from RSS feeds and news APIs **[ASSUMPTION]** |
| De-duplicate | Cluster articles about the same story using embeddings |
| Rank | Score stories against each user's topics and keywords |
| Summarise | LLM writes a 3 to 5 sentence summary with links to all sources |
| Deliver | Web dashboard + daily email digest; Telegram/Slack later **[ASSUMPTION]** |
| Learn | Thumbs up/down and clicks adjust future ranking |

## 4. Target users **[ASSUMPTION]**

1. **Busy professional** — wants a 5-minute morning briefing on their industry.
2. **Founder / analyst** — tracks competitors, funding, regulation keywords.
3. **Small team** (phase 2) — shared topic board, digest posted to Slack.

## 5. Value proposition

"Your news, summarised and sourced, in five minutes a day." Differentiators: every summary cites its sources, duplicates are merged, and users control topics and sources.

## 6. Market and competition

| Alternative | Strength | Weakness the agent addresses |
|-------------|----------|------------------------------|
| Google News / Apple News | Free, broad | Limited control, no summaries per topic |
| Feedly (with AI features) | Powerful RSS | Complex, priced for power users |
| Newsletters (Morning Brew etc.) | Well written | Not personalised |
| ChatGPT/Claude manually | Flexible | Manual, no schedule, no memory |

## 7. Business model **[ASSUMPTION]**

- **Free:** 3 topics, daily digest, 7-day history.
- **Pro (~$6–8/month):** unlimited topics, custom sources, hourly alerts, 1-year history.
- **Team (~$5/user/month, phase 2):** shared boards, Slack delivery.

## 8. Cost estimate (monthly, early stage)

| Item | Estimate | Notes |
|------|----------|-------|
| Railway (web + worker + cron + Postgres) | $10–30 | Usage-based; Hobby/Pro plan |
| LLM API | $20–100 | Depends on articles/day; cluster first, summarise once per story |
| News API | $0–50 | Free tiers exist; paid for commercial use |
| Email (Resend/Postmark/SendGrid) | $0–20 | Free tier covers early users |
| Domain + monitoring | ~$5 | |
| **Total** | **~$35–200** | Scales mainly with LLM usage |

Key cost lever: summarise each **story cluster** once and reuse it for all users, rather than per user.

## 9. Success metrics (KPIs)

| KPI | Target after 3 months |
|-----|----------------------|
| Weekly active users | 100 |
| Digest open rate | > 40% |
| Summary rated helpful (thumbs up) | > 80% |
| Free to paid conversion | 3–5% |
| LLM cost per active user | < $0.50/month |
| Pipeline success rate | > 99% of scheduled runs |

## 10. Risks and mitigations

| Risk | Impact | Mitigation |
|------|--------|-----------|
| Inaccurate or hallucinated summaries | Trust loss | Summarise only from fetched text, always link sources, user feedback, eval set |
| Copyright / publisher terms | Legal | Use RSS/APIs within terms, short summaries, link to originals, no full-text republishing |
| LLM cost growth | Margin | Cluster-level summaries, caching, cheaper model for triage, daily budget cap |
| Source outages / API limits | Stale content | Multiple sources, retries, health monitoring |
| Bias in source selection | Reputation | Diverse default sources, user control, transparency |
| Data privacy (GDPR) | Legal | Minimal data, deletion on request, see SECURITY.md |

## 11. Recommendation

Proceed with a 6-week MVP (see PROJECT_PLAN.md) for a single-user/small beta, validate engagement metrics, then decide on paid plans and team features.

## 12. Open questions for the owner

1. Which topics and regions matter most?
2. Personal tool or product for other users?
3. Preferred delivery channel (email, Telegram, Slack, WhatsApp)?
4. Language(s) of the news and summaries?
5. Budget ceiling per month?
