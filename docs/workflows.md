# LifeOS — Productivity Workflows

This document describes the recommended daily, weekly, and monthly routines
for using the LifeOS platform effectively.

---

## Daily Workflow (~10–15 minutes)

### Morning Check-in (5 minutes)

1. **Open Homepage** (`https://lifeos.home`)
   - Review today's tasks widget (Vikunja)
   - Review today's calendar events (Nextcloud)
   - Check any overdue tasks or upcoming deadlines
   - Note any finance alerts (budget exceeded)

2. **Add tasks for the day** in Vikunja
   - Drag from backlog or create new tasks
   - Set due dates and priorities

3. **Open Trilium** (optional, 2–3 min)
   - Start a new daily journal entry using the Daily Note template
   - Note key intentions for the day

### Evening Check-out (5 minutes)

1. **Update task statuses** in Vikunja
   - Mark completed tasks
   - Move unfinished tasks or re-prioritize

2. **Log any expenses** in Firefly III
   - Add transactions for the day (if not using bank import)

3. **Write a brief journal entry** in Trilium
   - What was accomplished
   - Blockers or notes

### Automated Daily Actions (via n8n)

| Time | Automation |
|---|---|
| 07:00 | ntfy notification: "Good morning — N tasks due today" |
| 07:00 | ntfy notification: "Today's calendar: X events" |
| 20:00 | ntfy reminder: "Log your expenses for today" |
| 23:00 | n8n collects daily metrics → writes to PostgreSQL analytics |

---

## Weekly Workflow (~30–45 minutes, Sunday or Monday morning)

### Weekly Review

1. **Open Grafana** — Productivity Dashboard
   - Review tasks completed this week vs. last week
   - Check journal entry streak
   - Check calendar load

2. **Open Plane** — Epic and Project Review
   - Review progress on active epics
   - Add or re-prioritize subtasks
   - Note any blocked items

3. **Open Firefly III** — Brief Financial Review
   - Check current spending vs. budget for the month
   - Note any unusual transactions
   - Review budget progress

4. **Open Vikunja** — Weekly Planning
   - Archive or close completed tasks
   - Create tasks for the upcoming week
   - Assign to projects

5. **Open Trilium** — Weekly Note
   - Use the Weekly Review template
   - Write: What went well? What didn't? What to improve?

### Weekly Planning (after Review)

1. Set the top 3 priorities for the week in Vikunja
2. Update any Plane epic progress
3. Schedule any important events in Nextcloud Calendar
4. Set any financial reminders or upcoming bills

### Automated Weekly Actions (via n8n)

| Time | Automation |
|---|---|
| Sunday 18:00 | ntfy: "Time for your weekly review" |
| Sunday 18:00 | n8n creates a new Weekly Review note in Trilium |
| Sunday 18:00 | n8n sends weekly task summary to ntfy |
| Monday 07:00 | ntfy: "This week's top priorities: [top 3 tasks]" |
| Weekly | n8n writes weekly metrics to PostgreSQL |

---

## Monthly Workflow (~1–2 hours, first weekend of each month)

### Monthly Review

1. **Open Grafana** — Life Overview Dashboard
   - Review full month productivity trends
   - Check journal streak and notes written
   - Review calendar load trends

2. **Open Grafana** — Financial Dashboard
   - Review monthly spending by category
   - Check savings rate vs. goal
   - Review budget adherence per category

3. **Open Plane** — Long-term Goal Review
   - Review all active epics and milestones
   - Mark completed milestones
   - Adjust timelines or priorities

4. **Open Firefly III** — Monthly Financial Review
   - Set budgets for the next month
   - Review bills and recurring payments
   - Update savings goals (piggy banks)

5. **Open Trilium** — Monthly Note
   - Use the Monthly Review template
   - Write: Top achievements, key learnings, goals for next month

### Monthly Planning

1. Update Plane epics with new work planned for the month
2. Create high-priority tasks in Vikunja for the month
3. Adjust financial budgets in Firefly III
4. Plan any major calendar events in Nextcloud

### Automated Monthly Actions (via n8n)

| Time | Automation |
|---|---|
| 1st of month, 08:00 | ntfy: "Monthly review time — check Grafana Finance dashboard" |
| 1st of month, 08:00 | n8n creates Monthly Review note in Trilium |
| 1st of month, 08:00 | n8n sends monthly financial summary to ntfy |
| Monthly | n8n writes monthly rollup metrics to PostgreSQL |

---

## Notification Channels (ntfy Topics)

| Topic | Trigger |
|---|---|
| `lifeos/planning` | Daily digest, weekly review reminder, monthly review reminder |
| `lifeos/tasks` | Task due today, task overdue, upcoming deadline |
| `lifeos/finance` | Budget category exceeded, savings milestone reached |
| `lifeos/goals` | Epic milestone completed, long-term goal progress update |

Subscribe to all topics in the ntfy mobile app for consolidated notifications.

---

## Trilium Note Templates

The following templates should be created in Trilium under a `Templates` note:

### Daily Journal Template

```markdown
# Daily Journal — {{date}}

## Intentions for today
- 

## Tasks completed
- 

## Notes / observations
- 

## Expenses logged?
[ ] Yes  [ ] No

## How was today?
Rating: /10
```

### Weekly Review Template

```markdown
# Weekly Review — Week {{week}} ({{date_start}} – {{date_end}})

## What went well this week?
- 

## What didn't go well?
- 

## Top tasks completed
- 

## Epic / project progress
- 

## Finance snapshot
- Budget status:
- Notable expenses:

## Focus for next week
1. 
2. 
3. 
```

### Monthly Review Template

```markdown
# Monthly Review — {{month}} {{year}}

## Top achievements this month
- 

## Key learnings
- 

## Metrics summary
- Tasks completed:
- Journal entries:
- Budget adherence:
- Savings rate:

## Epic progress
- 

## Goals for next month
1. 
2. 
3. 

## Financial plan for next month
- Budget adjustments:
- Savings goal updates:
```

---

## Tips for Long-term Sustainability

1. **Keep daily check-ins short** — The 10-minute daily routine should never feel heavy.
2. **Let automation handle reminders** — Don't rely on memory; let ntfy push reminders.
3. **Homepage is your starting point** — Always open Homepage first, not individual apps.
4. **Don't try to log everything** — Focus on high-signal data (tasks, finances, key journal entries).
5. **Use the Weekly Review to catch up** — If you miss daily logging, catch up in the weekly review.
6. **Grafana dashboards motivate** — Seeing streaks and trends makes the system rewarding to use.
