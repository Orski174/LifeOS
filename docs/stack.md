# LifeOS — Stack Selection Rationale

## Final Recommended Stack

| Category | Tool Selected | Alternatives Considered | Decision |
|---|---|---|---|
| Knowledge / Journal | **TriliumNext Notes** | Trilium (original), Joplin, Logseq | TriliumNext is the actively maintained fork with better Kubernetes support |
| Tasks / Projects | **Vikunja** | Todoist clone, Gitea Issues | Best self-hosted Todoist replacement; REST API, CalDAV sync, webhooks |
| Long-term Goals / Epics | **Plane** | Linear clone, Taiga | Closest open-source Linear analog; epics, roadmaps, milestones |
| Calendar / Reminders | **Nextcloud** (Calendar + Tasks) | Radicale (CalDAV only) | Nextcloud adds file sync, contacts; CalDAV interops with Vikunja |
| Notifications | **ntfy** | Gotify | ntfy is simpler, scriptable, has Android/iOS/web apps and a REST API |
| Unified Dashboard | **Homepage** | Glance | Homepage has more mature service integrations and widget ecosystem |
| Automation | **n8n** | Node-RED | n8n has native API nodes, better UI, lower code for complex flows |
| Personal Finance | **Firefly III** | Actual Budget | Firefly III is more mature, has better API, rule engine, and reporting |
| Analytics | **Grafana** | Metabase | Grafana is the standard for homelab analytics; flexible datasources |
| Metrics Storage | **PostgreSQL** (analytics schema) | InfluxDB, TimescaleDB | PostgreSQL is already used by other services; keeps stack minimal |
| SSO | **Authentik** | Keycloak | Already deployed in homelab; excellent Traefik forward-auth support |

---

## Detailed Rationale

### TriliumNext Notes (Knowledge & Journal)

**Why**: TriliumNext is the community-maintained successor to Trilium Notes.
It provides a hierarchical note-taking system with:
- Rich text and Markdown editing
- Code blocks and scripted notes
- REST API for external integrations
- Self-contained SQLite storage (easy backup)
- Template system (ideal for daily journal templates)

**Workflow integration**: n8n can create new journal entries via the Trilium API
when a new epic is created in Plane, or as part of daily/weekly planning reminders.

---

### Vikunja (Task Management)

**Why**: Vikunja is a feature-complete open-source task management tool that supports:
- Tasks, projects, teams
- Kanban boards and Gantt charts
- CalDAV sync with Nextcloud Calendar
- REST API and webhooks
- Recurring tasks
- Due dates and reminders (via ntfy integration)

**Workflow integration**: Vikunja webhooks trigger n8n flows for:
- Overdue task notifications
- Weekly completion metrics pushed to PostgreSQL analytics

---

### Plane (Long-term Goals / Epics)

**Why**: Plane is the best open-source alternative to Linear for managing:
- Epics and cycles (sprints)
- Long-horizon projects
- Milestones and roadmaps

**Workflow integration**: n8n polls Plane API for:
- New epics → creates Trilium journal template
- Milestone completion → sends ntfy notification
- Monthly goal progress → written to analytics DB

---

### Nextcloud (Calendar & Contacts)

**Why**: Nextcloud provides:
- CalDAV calendar server
- CardDAV contacts server
- Files sync
- Deck (Kanban complement)
- Broad mobile app ecosystem

**Workflow integration**:
- Vikunja syncs due dates → Nextcloud CalDAV
- n8n reads calendar events for weekly workload analytics

---

### ntfy (Notifications)

**Why**: ntfy is the simplest push notification server:
- Single binary / single Docker image
- Topic-based publish/subscribe
- REST API: `curl -d "message" ntfy.example.com/my-topic`
- Web, Android, iOS clients
- No account required; self-hosted topics

**Notification topics used**:
- `lifeos-planning` — daily/weekly/monthly reminders
- `lifeos-tasks` — overdue task alerts
- `lifeos-finance` — budget alerts, financial milestones
- `lifeos-goals` — epic and milestone notifications

---

### Homepage (Unified Dashboard)

**Why**: Homepage provides:
- YAML-based configuration (version-controlled)
- Service status badges
- API-based widgets (Vikunja, Nextcloud, Grafana, Firefly III)
- Fast, lightweight

**Glance** was considered but Homepage has better coverage of the specific
service APIs used in this stack (Vikunja, Plane, Firefly III).

---

### n8n (Automation)

**Why**: n8n provides:
- 400+ built-in node types
- HTTP Request node for any REST API
- Cron and webhook triggers
- PostgreSQL node for direct analytics writes
- CalDAV node for Nextcloud
- Excellent self-hosting story with Helm chart

**Node-RED** was considered but n8n has a better UI, more maintained integrations,
and native JSON handling for modern REST APIs.

---

### Firefly III (Personal Finance)

**Why**: Firefly III is the most mature self-hosted personal finance manager:
- Double-entry bookkeeping
- Import from CSV, bank exports
- Rule engine for automatic categorization
- Budgets, piggy banks (savings goals), bills tracking
- REST API with full CRUD
- Recurring transactions
- Rich reporting UI

**Actual Budget** was considered but Firefly III has a more complete API
suitable for n8n integrations and Grafana analytics.

---

### Grafana + PostgreSQL (Analytics)

**Why**: Grafana is the standard homelab visualization tool.
Using PostgreSQL as the analytics backend (via a dedicated `lifeos_metrics` schema)
avoids adding InfluxDB/TimescaleDB to the stack.

n8n workflows collect metrics from all service APIs and write structured rows
to PostgreSQL tables. Grafana queries these tables directly.

**Architecture**: All analytics are stored in a dedicated `lifeos_metrics` database
on the shared PostgreSQL cluster, with tables for each domain:
- `task_metrics` (daily task counts from Vikunja)
- `journal_metrics` (daily note counts from Trilium)
- `calendar_metrics` (daily event counts from Nextcloud CalDAV)
- `financial_metrics` (daily transaction summaries from Firefly III)
- `goal_metrics` (weekly epic progress from Plane)

---

## Components NOT Added

| Tool | Reason Not Used |
|---|---|
| Prometheus | No time-series app metrics needed; PostgreSQL analytics covers all use cases |
| InfluxDB | PostgreSQL handles all analytics; avoids stack complexity |
| Metabase | Grafana covers all visualization needs |
| Glance | Homepage is more mature and has better service widget support |
| Node-RED | n8n covers all automation needs with better usability |
| Actual Budget | Firefly III has a more complete API for analytics integration |
| Gitea/Forgejo | Not needed for this productivity use case |

---

## Future Enhancements (Phase 2)

| Enhancement | Tool | Notes |
|---|---|---|
| Habit tracking | Habitica (self-hosted) or custom Vikunja recurring tasks | Simple habit streaks |
| Life metrics collection | Custom n8n → PostgreSQL pipeline | Sleep, exercise, mood logging |
| AI journal summarization | Ollama + n8n AI node | Local LLM weekly summary |
| Goal progress forecasting | Grafana forecasting plugin | Linear extrapolation from metrics |
| Personal data warehouse | Redash or evidence.dev | Advanced SQL analytics UI |
| Mobile app | Vikunja mobile, ntfy mobile, Nextcloud mobile | All have native apps |
