-- LifeOS Analytics Schema
-- Database: lifeos_metrics
-- Run as: lifeos_analytics user, or superuser with SET ROLE lifeos_analytics
--
-- Apply with:
--   kubectl exec -it postgresql-0 -n lifeos-storage -- \
--     psql -U postgres -d lifeos_metrics -f /tmp/init-analytics-schema.sql
--
-- Or run via n8n PostgreSQL node on first setup.

-- ─────────────────────────────────────────────────────────────────
-- Task Metrics
-- Populated by: n8n analytics-data-collection workflow (daily)
-- ─────────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS task_metrics (
    id          SERIAL PRIMARY KEY,
    date        DATE NOT NULL,
    project     TEXT NOT NULL DEFAULT '__all__',
    completed   INTEGER NOT NULL DEFAULT 0,
    created     INTEGER NOT NULL DEFAULT 0,
    overdue     INTEGER NOT NULL DEFAULT 0,
    in_progress INTEGER NOT NULL DEFAULT 0,
    total_open  INTEGER NOT NULL DEFAULT 0,
    recorded_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE UNIQUE INDEX IF NOT EXISTS task_metrics_date_project_idx
    ON task_metrics (date, project);

COMMENT ON TABLE task_metrics IS
    'Daily task statistics from Vikunja. One row per day per project.';

-- ─────────────────────────────────────────────────────────────────
-- Journal Metrics
-- Populated by: n8n analytics-data-collection workflow (daily)
-- ─────────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS journal_metrics (
    id              SERIAL PRIMARY KEY,
    date            DATE NOT NULL UNIQUE,
    notes_created   INTEGER NOT NULL DEFAULT 0,
    notes_modified  INTEGER NOT NULL DEFAULT 0,
    journal_entry   BOOLEAN NOT NULL DEFAULT FALSE,
    streak_day      INTEGER NOT NULL DEFAULT 0,
    recorded_at     TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

COMMENT ON TABLE journal_metrics IS
    'Daily journaling statistics from TriliumNext. One row per day.';
COMMENT ON COLUMN journal_metrics.journal_entry IS
    'TRUE if at least one daily journal entry was created on this date.';
COMMENT ON COLUMN journal_metrics.streak_day IS
    'Current consecutive journaling streak in days as of this date.';

-- ─────────────────────────────────────────────────────────────────
-- Calendar Metrics
-- Populated by: n8n analytics-data-collection workflow (daily)
-- ─────────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS calendar_metrics (
    id              SERIAL PRIMARY KEY,
    date            DATE NOT NULL UNIQUE,
    events_count    INTEGER NOT NULL DEFAULT 0,
    busy_hours      NUMERIC(5,2) NOT NULL DEFAULT 0,
    free_hours      NUMERIC(5,2) NOT NULL DEFAULT 0,
    recorded_at     TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

COMMENT ON TABLE calendar_metrics IS
    'Daily calendar statistics from Nextcloud CalDAV. One row per day.';

-- ─────────────────────────────────────────────────────────────────
-- Financial Metrics
-- Populated by: n8n analytics-data-collection workflow (daily)
-- ─────────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS financial_metrics (
    id               SERIAL PRIMARY KEY,
    date             DATE NOT NULL,
    category         TEXT NOT NULL,
    amount           NUMERIC(12,2) NOT NULL DEFAULT 0,
    transaction_type TEXT NOT NULL CHECK (transaction_type IN ('expense','income','transfer')),
    budget_limit     NUMERIC(12,2),
    budget_spent     NUMERIC(12,2),
    recorded_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE UNIQUE INDEX IF NOT EXISTS financial_metrics_date_cat_type_idx
    ON financial_metrics (date, category, transaction_type);

COMMENT ON TABLE financial_metrics IS
    'Daily financial statistics from Firefly III. One row per day per category per type.';
COMMENT ON COLUMN financial_metrics.budget_limit IS
    'Monthly budget limit for this category (may be NULL if no budget set).';
COMMENT ON COLUMN financial_metrics.budget_spent IS
    'Total spent against budget for this category this month.';

-- ─────────────────────────────────────────────────────────────────
-- Goal Metrics
-- Populated by: n8n analytics-data-collection workflow (weekly)
-- ─────────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS goal_metrics (
    id                  SERIAL PRIMARY KEY,
    week_start          DATE NOT NULL,
    epic_id             TEXT NOT NULL,
    epic_name           TEXT NOT NULL,
    issues_total        INTEGER NOT NULL DEFAULT 0,
    issues_completed    INTEGER NOT NULL DEFAULT 0,
    issues_in_progress  INTEGER NOT NULL DEFAULT 0,
    completion_pct      NUMERIC(5,2) NOT NULL DEFAULT 0 CHECK (completion_pct BETWEEN 0 AND 100),
    recorded_at         TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE UNIQUE INDEX IF NOT EXISTS goal_metrics_week_epic_idx
    ON goal_metrics (week_start, epic_id);

COMMENT ON TABLE goal_metrics IS
    'Weekly epic/goal progress from Plane. One row per week per epic.';
COMMENT ON COLUMN goal_metrics.week_start IS
    'ISO date of the Monday of the week this data represents.';
COMMENT ON COLUMN goal_metrics.completion_pct IS
    'Percentage of issues completed (0-100).';

-- ─────────────────────────────────────────────────────────────────
-- Useful views for Grafana dashboards
-- ─────────────────────────────────────────────────────────────────

CREATE OR REPLACE VIEW weekly_task_summary AS
SELECT
    date_trunc('week', date)::date AS week_start,
    SUM(completed) AS total_completed,
    SUM(created) AS total_created,
    MAX(total_open) AS end_of_week_open,
    MAX(overdue) AS max_overdue
FROM task_metrics
GROUP BY 1
ORDER BY 1;

COMMENT ON VIEW weekly_task_summary IS
    'Weekly rollup of task metrics for trend analysis.';

CREATE OR REPLACE VIEW monthly_financial_summary AS
SELECT
    date_trunc('month', date)::date AS month_start,
    SUM(CASE WHEN transaction_type = 'income' THEN amount ELSE 0 END) AS income,
    SUM(CASE WHEN transaction_type = 'expense' THEN amount ELSE 0 END) AS expenses,
    SUM(CASE WHEN transaction_type = 'income' THEN amount ELSE 0 END) -
    SUM(CASE WHEN transaction_type = 'expense' THEN amount ELSE 0 END) AS net_savings,
    ROUND(
        (SUM(CASE WHEN transaction_type = 'income' THEN amount ELSE 0 END) -
         SUM(CASE WHEN transaction_type = 'expense' THEN amount ELSE 0 END)) /
        NULLIF(SUM(CASE WHEN transaction_type = 'income' THEN amount ELSE 0 END), 0) * 100,
        2
    ) AS savings_rate_pct
FROM financial_metrics
GROUP BY 1
ORDER BY 1;

COMMENT ON VIEW monthly_financial_summary IS
    'Monthly financial rollup: income, expenses, savings, and savings rate.';

CREATE OR REPLACE VIEW journal_streak_current AS
SELECT
    date,
    journal_entry,
    streak_day,
    CASE WHEN streak_day > 0 THEN TRUE ELSE FALSE END AS on_streak
FROM journal_metrics
ORDER BY date DESC
LIMIT 1;

COMMENT ON VIEW journal_streak_current IS
    'Current journal streak status (latest day).';
