# UI/UX Design: AI News Agent

**Version:** 0.1 (draft) · **Date:** 2026-12-16

> Items marked **[ASSUMPTION]** are defaults.

## 1. Design principles

1. **Five-minute read** — the briefing should be scannable in minutes.
2. **Trust through sources** — every summary shows where it came from.
3. **User in control** — topics, sources and frequency are easy to change.
4. **Calm** — no infinite scroll, no clickbait, minimal notifications.
5. **Accessible** — WCAG 2.1 AA contrast, keyboard navigation, screen-reader labels.

## 2. Personas

| Persona | Need | Key screen |
|---------|------|-----------|
| Sara, marketing manager | Morning industry briefing | Email digest, Today feed |
| Omar, startup founder | Track competitors and funding | Keyword alerts, Topic page |
| Lina, student | Learn about AI news simply | Story detail with plain summary |

## 3. User journeys

**Onboarding (< 2 minutes):** Landing → Sign up (email) → Pick topics (chips) → Optional keywords → Choose digest time + timezone → See first briefing.

**Daily use:** Open email digest → Scan 5–10 headlines → Click "Read more" → Story page with full summary and sources → 👍/👎.

**Customise:** Settings → Topics / Sources / Delivery → Save → Confirmation toast.

## 4. Information architecture

```
/                 Landing (public)
/signup, /login
/onboarding       Topics → Keywords → Schedule
/today            Main briefing feed
/topics/:slug     Feed filtered by topic
/story/:id        Story detail (summary + all sources)
/saved            Saved stories
/settings         Profile · Topics · Sources · Delivery · Account (export/delete)
/admin            Sources health, agent runs, costs (admin only)
```

## 5. Key screens (wireframes)

### 5.1 Today feed
```
┌───────────────────────────────────────────────────────────┐
│ ◉ NewsAgent     Today  Topics▾  Saved        🔍   ⚙  (Y) │
├───────────────────────────────────────────────────────────┤
│ Good morning, Youssra · Wed 16 Dec · Updated 12:00        │
│ [All] [AI] [Business] [Tech] [World]  + add topic         │
├───────────────────────────────────────────────────────────┤
│ AI · 2h ago · 6 sources                                    │
│ ■ EU finalises guidance for AI Act compliance              │
│   Three-sentence summary of the story goes here, written   │
│   in plain language with the key facts and numbers...      │
│   Reuters · The Verge · +4          👍 👎  ☆ Save   ⋯       │
├───────────────────────────────────────────────────────────┤
│ Business · 4h ago · 3 sources                              │
│ ■ ...                                                     │
└───────────────────────────────────────────────────────────┘
```

### 5.2 Story detail
```
┌───────────────────────────────────────────────────────────┐
│ ← Back                                                     │
│ EU finalises guidance for AI Act compliance                │
│ AI · Regulation · first seen 08:10 · updated 11:40         │
│                                                            │
│ Summary                                                    │
│ • Key point one [1]                                        │
│ • Key point two [2]                                        │
│ • Why it matters: ...                                      │
│                                                            │
│ Sources (6)                                                │
│ [1] Reuters — headline ↗          08:10                    │
│ [2] The Verge — headline ↗        09:02                    │
│                                                            │
│ ⓘ AI-generated summary. Check sources for full details.    │
│ Was this helpful?  👍  👎   Report a problem                │
└───────────────────────────────────────────────────────────┘
```

### 5.3 Onboarding — pick topics
```
┌──────────────────────────────────────┐
│ What do you want to follow?   1 of 3 │
│ (AI)✓ (Tech)✓ (Business) (World)     │
│ (Science) (Health) (Sports) (Crypto) │
│ Keywords: [ OpenAI, Railway, ...   ] │
│                        [ Continue → ]│
└──────────────────────────────────────┘
```

### 5.4 Email digest
```
Subject: Your briefing · 16 Dec · 7 stories
─────────────────────────────────────────
Top story
EU finalises guidance for AI Act...  (2–3 sentences)  Read →
─────────────────────────────────────────
AI (3) · Business (2) · Tech (2)
• Headline — one-line summary  Read →
...
─────────────────────────────────────────
Manage topics · Change time · Unsubscribe
```

### 5.5 Settings → Delivery
Digest on/off · Time picker · Timezone · Frequency (daily / weekdays / weekly) · Max stories (5/10/20) · Channel (Email now; Telegram/Slack "coming soon").

### 5.6 Admin
Table of sources with status (OK / failing / last fetched), agent run history (duration, articles, clusters, LLM tokens, cost), daily budget meter.

## 6. States

| State | Behaviour |
|-------|-----------|
| Empty (new user) | "Your first briefing is being prepared" with progress, sample stories |
| Loading | Skeleton cards, not spinners |
| No new stories | "You're all caught up" + last update time |
| Error | Friendly message + retry; never show stack traces |
| Offline source | Small badge on admin page only |

## 7. Visual design system **[ASSUMPTION]**

| Token | Value |
|-------|-------|
| Font | Inter (UI), Source Serif (headlines optional) |
| Base size | 16px, line-height 1.5 |
| Primary | #2563EB (blue 600) |
| Text | #111827 / muted #6B7280 |
| Background | #FFFFFF, surface #F9FAFB; dark mode #0B1220 / #111827 |
| Success / Warning / Danger | #16A34A / #D97706 / #DC2626 |
| Radius | 8px cards, 999px chips |
| Spacing scale | 4, 8, 12, 16, 24, 32, 48 |
| Topic colours | Distinct accessible hues per topic, shown as small dot + label (never colour alone) |

Components: Top nav, Topic chip, Story card, Source list, Feedback buttons, Toast, Modal, Form field, Time picker, Empty state, Skeleton.

## 8. Responsive

Mobile first. Single column under 640px; bottom tab bar (Today, Topics, Saved, Settings). Desktop max content width 720px for readability, optional right sidebar with topics.

## 9. Content and tone

Plain, neutral, factual. Summaries avoid opinions, use numbers and names, and include "Why it matters" in one line. Label AI-generated content clearly.

## 10. Usability testing plan

5 users, tasks: complete onboarding, find a story about a topic, change digest time, give feedback. Success: each task < 1 minute without help; SUS score > 75.
