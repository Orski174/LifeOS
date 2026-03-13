# LifeOS — Analytics Layer Design

## Overview

The analytics layer aggregates data from all LifeOS services into a central
PostgreSQL database, visualized through Grafana dashboards.

```
Service APIs ──► n8n Pipelines ──► PostgreSQL (lifeos_metrics) ──► Grafana
```

---

## PostgreSQL Schema: `lifeos_metrics`

### Task Metrics (`task_metrics`)

Populated by: n8n Vikunja API pipeline (daily)

```sql
CREATE TABLE task_metrics (
    id          SERIAL PRIMARY KEY,
    date        DATE NOT NULL,
    project     TEXT,
    completed   INTEGER DEFAULT 0,
    created     INTEGER DEFAULT 0,
    overdue     INTEGER DEFAULT 0,
    in_progress INTEGER DEFAULT 0,
    total_open  INTEGER DEFAULT 0,
    recorded_at TIMESTAMP DEFAULT NOW()
);
CREATE UNIQUE INDEX ON task_metrics (date, project);
```

**Metrics collected**:
- Tasks completed per day / per project
- New tasks created per day
- Overdue task count
- Total open backlog size

---

### Journal Metrics (`journal_metrics`)

Populated by: n8n Trilium API pipeline (daily)

```sql
CREATE TABLE journal_metrics (
    id                SERIAL PRIMARY KEY,
    date              DATE NOT NULL UNIQUE,
    notes_created     INTEGER DEFAULT 0,
    notes_modified    INTEGER DEFAULT 0,
    journal_entry     BOOLEAN DEFAULT FALSE,
    streak_day        INTEGER DEFAULT 0,
    recorded_at       TIMESTAMP DEFAULT NOW()
);
```

**Metrics collected**:
- Notes created per day
- Notes modified per day
- Whether a daily journal entry was written (boolean)
- Current journaling streak

---

### Calendar Metrics (`calendar_metrics`)

Populated by: n8n Nextcloud CalDAV pipeline (daily)

```sql
CREATE TABLE calendar_metrics (
    id              SERIAL PRIMARY KEY,
    date            DATE NOT NULL UNIQUE,
    events_count    INTEGER DEFAULT 0,
    busy_hours      NUMERIC(5,2) DEFAULT 0,
    free_hours      NUMERIC(5,2) DEFAULT 0,
    recorded_at     TIMESTAMP DEFAULT NOW()
);
```

**Metrics collected**:
- Events scheduled per day
- Total busy hours per day
- Free hours per day (for workload analysis)

---

### Financial Metrics (`financial_metrics`)

Populated by: n8n Firefly III API pipeline (daily)

```sql
CREATE TABLE financial_metrics (
    id              SERIAL PRIMARY KEY,
    date            DATE NOT NULL,
    category        TEXT NOT NULL,
    amount          NUMERIC(12,2) DEFAULT 0,
    transaction_type TEXT,         -- 'expense' | 'income' | 'transfer'
    budget_limit    NUMERIC(12,2),
    budget_spent    NUMERIC(12,2),
    recorded_at     TIMESTAMP DEFAULT NOW()
);
CREATE UNIQUE INDEX ON financial_metrics (date, category, transaction_type);
```

**Metrics collected**:
- Daily spending by category
- Income recorded
- Budget spent vs. limit per category
- Monthly savings (income - expenses)

---

### Goal Metrics (`goal_metrics`)

Populated by: n8n Plane API pipeline (weekly)

```sql
CREATE TABLE goal_metrics (
    id                  SERIAL PRIMARY KEY,
    week_start          DATE NOT NULL,
    epic_id             TEXT NOT NULL,
    epic_name           TEXT,
    issues_total        INTEGER DEFAULT 0,
    issues_completed    INTEGER DEFAULT 0,
    issues_in_progress  INTEGER DEFAULT 0,
    completion_pct      NUMERIC(5,2) DEFAULT 0,
    recorded_at         TIMESTAMP DEFAULT NOW()
);
CREATE UNIQUE INDEX ON goal_metrics (week_start, epic_id);
```

**Metrics collected**:
- Weekly epic completion percentage
- Issues completed vs. total per epic
- In-progress issue count per epic

---

## n8n Analytics Pipelines

### 1. Daily Task Metrics Pipeline

**Schedule**: Every day at 23:00

```
Cron Trigger
    │
    ▼
HTTP Request: GET /api/v1/tasks (Vikunja) — filter: completed today
    │
    ▼
Function: Count by project, sum completed/created/overdue
    │
    ▼
PostgreSQL: INSERT INTO task_metrics (upsert by date+project)
```

---

### 2. Daily Journal Metrics Pipeline

**Schedule**: Every day at 23:15

```
Cron Trigger
    │
    ▼
HTTP Request: GET /api/notes (Trilium) — filter: modified today
    │
    ▼
Function: Count notes, check for daily journal entry existence
    │
    ▼
PostgreSQL: INSERT INTO journal_metrics (upsert by date)
```

---

### 3. Daily Calendar Metrics Pipeline

**Schedule**: Every day at 23:30

```
Cron Trigger
    │
    ▼
HTTP Request: CalDAV REPORT (Nextcloud) — events for today
    │
    ▼
Function: Count events, sum duration (busy hours), calculate free time
    │
    ▼
PostgreSQL: INSERT INTO calendar_metrics (upsert by date)
```

---

### 4. Daily Financial Metrics Pipeline

**Schedule**: Every day at 23:45

```
Cron Trigger
    │
    ▼
HTTP Request: GET /api/v1/transactions (Firefly III) — filter: today
    │
    ▼
HTTP Request: GET /api/v1/budgets (Firefly III) — current month
    │
    ▼
Function: Group by category, sum amounts, attach budget data
    │
    ▼
PostgreSQL: INSERT INTO financial_metrics (upsert by date+category)
```

---

### 5. Weekly Goal Metrics Pipeline

**Schedule**: Every Sunday at 22:00

```
Cron Trigger
    │
    ▼
HTTP Request: GET /api/v1/projects/{id}/issues (Plane) — all epics
    │
    ▼
Function: Calculate completion % per epic, count by state
    │
    ▼
PostgreSQL: INSERT INTO goal_metrics (upsert by week_start+epic_id)
```

---

## Grafana Dashboard Structure

### Dashboard 1: Life Overview

**Purpose**: High-level summary of all life domains

**Panels**:

| Panel | Type | Query |
|---|---|---|
| Tasks completed this week | Stat | `SELECT SUM(completed) FROM task_metrics WHERE date >= date_trunc('week', NOW())` |
| Journal streak | Stat | `SELECT MAX(streak_day) FROM journal_metrics WHERE date >= NOW()-INTERVAL '7 days'` |
| Monthly spending vs. budget | Gauge | `SELECT SUM(budget_spent)/SUM(budget_limit)*100 FROM financial_metrics WHERE ...` |
| Active epics progress | Bar chart | `SELECT epic_name, completion_pct FROM goal_metrics WHERE week_start = ...` |
| Tasks over time | Time series | `SELECT date, SUM(completed) FROM task_metrics GROUP BY date ORDER BY date` |
| Busy hours per day | Time series | `SELECT date, busy_hours FROM calendar_metrics ORDER BY date` |

---

### Dashboard 2: Productivity Analytics

**Purpose**: Detailed productivity trends

**Panels**:

| Panel | Type | Query |
|---|---|---|
| Tasks completed per week | Time series | Weekly rollup from task_metrics |
| Tasks by project | Bar chart | GROUP BY project |
| Backlog trend | Time series | total_open over time |
| Overdue tasks trend | Time series | overdue over time |
| Journal entries per week | Bar chart | Weekly SUM of journal_entry |
| Journal streak | Stat | Current streak |
| Notes created trend | Time series | notes_created over time |
| Workload heatmap | Heatmap | busy_hours by day of week |
| Free time trend | Time series | free_hours over time |

---

### Dashboard 3: Financial Analytics

**Purpose**: Personal finance overview and budgeting

**Panels**:

| Panel | Type | Query |
|---|---|---|
| Monthly spending by category | Pie chart | SUM(amount) GROUP BY category for current month |
| Spending trend | Time series | Daily total spending over last 90 days |
| Budget adherence | Bar gauge | budget_spent / budget_limit per category |
| Income vs. expenses | Time series | Monthly income and expenses |
| Savings rate | Stat | (income - expenses) / income * 100 |
| Top spending categories | Table | TOP 10 by amount this month |
| Budget vs. actual | Bar chart | Side-by-side budget_limit vs. budget_spent |

---

### Dashboard 4: Goal Progress

**Purpose**: Long-term goal and epic tracking

**Panels**:

| Panel | Type | Query |
|---|---|---|
| Epic completion % | Bar gauge | completion_pct per epic (latest week) |
| Epic progress over time | Time series | completion_pct per epic over weeks |
| Issues completed this week | Stat | SUM(issues_completed) for this week |
| Epics near completion | Table | completion_pct > 70% |
| Goal velocity | Time series | Weekly issues_completed trend |

---

## Grafana Datasource Configuration

The Grafana `LifeOS Analytics (PostgreSQL)` datasource (UID
`lifeos-analytics-pg`) connects to the `lifeos_metrics` PostgreSQL database.
See `grafana/datasources/postgresql.yaml` for the provisioning configuration.

---

## Alerting

Grafana alerts can be configured on the analytics data:

| Alert | Condition | Notification Channel |
|---|---|---|
| No journal entry for 3 days | `journal_entry = FALSE` for 3 rows | ntfy `lifeos/planning` |
| Backlog growing >20% week over week | `total_open` increases | ntfy `lifeos/tasks` |
| Budget category > 90% spent | `budget_spent / budget_limit > 0.9` | ntfy `lifeos/finance` |
| Epic stalled (no progress in 2 weeks) | `completion_pct` unchanged | ntfy `lifeos/goals` |
