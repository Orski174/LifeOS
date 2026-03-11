# LifeOS — System Architecture

## High-Level Architecture Diagram

```
                                ┌─────────────────────────────────────────────────────────────────┐
                                │                   KUBERNETES CLUSTER                            │
                                │                                                                 │
 ┌──────────┐   HTTPS/Tailscale │  ┌──────────────────────────────────────────────────────────┐  │
 │  Browser │──────────────────►│  │                  TRAEFIK INGRESS                         │  │
 │  Mobile  │                   │  │   (TLS termination, ForwardAuth → Authentik middleware)  │  │
 └──────────┘                   │  └──────────┬────────┬────────┬────────┬────────┬───────────┘  │
                                │             │        │        │        │        │               │
                                │  ┌──────────┘  ┌─────┘  ┌────┘  ┌─────┘  ┌────┘               │
                                │  ▼             ▼        ▼       ▼        ▼                     │
                                │  ┌──────┐ ┌────────┐ ┌─────┐ ┌──────┐ ┌──────┐ ┌──────────┐  │
                                │  │Home  │ │Trilium │ │Viku-│ │Plane │ │Next- │ │Firefly   │  │
                                │  │page  │ │ Notes  │ │nja  │ │      │ │cloud │ │   III    │  │
                                │  └──┬───┘ └───┬────┘ └──┬──┘ └──┬───┘ └──┬───┘ └────┬─────┘  │
                                │     │         │         │       │        │           │         │
                                │  ┌──┘  ┌──────┘ ┌───────┘       └───┐    └──────┐   └──┐      │
                                │  ▼     ▼        ▼                   ▼           ▼      ▼      │
                                │  ┌──────────────────────────────────────────────────────────┐  │
                                │  │                    POSTGRESQL (shared)                   │  │
                                │  │  databases: vikunja | plane | firefly | nextcloud |      │  │
                                │  │            trilium(sqlite) | n8n | authentik             │  │
                                │  └──────────────────────────────────────────────────────────┘  │
                                │                                                                 │
                                │  ┌─────────────────────────────────────────────────────────┐   │
                                │  │                   AUTOMATION LAYER (n8n)                │   │
                                │  │                                                         │   │
                                │  │  ┌──────────────────┐   ┌───────────────────────────┐  │   │
                                │  │  │  Scheduled Flows  │   │    Event-Driven Flows     │  │   │
                                │  │  │  • Daily digest   │   │  • New epic → journal     │  │   │
                                │  │  │  • Weekly review  │   │  • Task due → notify      │  │   │
                                │  │  │  • Monthly finance│   │  • Finance alert → ntfy   │  │   │
                                │  │  │  • Analytics push │   │  • Goal milestone → ntfy  │  │   │
                                │  │  └────────┬─────────┘   └──────────────┬────────────┘  │   │
                                │  └───────────┼───────────────────────────┼───────────────┘   │
                                │              │                            │                    │
                                │              ▼                            ▼                    │
                                │  ┌───────────────────────┐  ┌────────────────────────────┐   │
                                │  │  ANALYTICS LAYER      │  │  NOTIFICATIONS (ntfy)      │   │
                                │  │                       │  │                            │   │
                                │  │  PostgreSQL / metrics │  │  Push to mobile/desktop    │   │
                                │  │  tables               │  │                            │   │
                                │  │       ▼               │  └────────────────────────────┘   │
                                │  │  Grafana Dashboards   │                                    │
                                │  │  • Life Overview      │                                    │
                                │  │  • Productivity       │                                    │
                                │  │  • Financial          │                                    │
                                │  │  • Goal Progress      │                                    │
                                │  └───────────────────────┘                                    │
                                │                                                                 │
                                │  ┌──────────────────────────────────────────────────────────┐  │
                                │  │               AUTHENTIK SSO                              │  │
                                │  │   OAuth2/OIDC provider for all services                  │  │
                                │  └──────────────────────────────────────────────────────────┘  │
                                └─────────────────────────────────────────────────────────────────┘
```

---

## Namespace Layout

```
lifeos-core          # Homepage, Authentik (if not already deployed)
lifeos-productivity  # Vikunja, Plane, Trilium Notes
lifeos-calendar      # Nextcloud
lifeos-finance       # Firefly III
lifeos-automation    # n8n
lifeos-analytics     # Grafana, PostgreSQL metrics tables
lifeos-notify        # ntfy
lifeos-storage       # Shared PostgreSQL, Redis
```

---

## Data Flow

### 1. User Authentication Flow

```
User Browser
    │
    ▼
Traefik IngressRoute
    │  ForwardAuth middleware
    ▼
Authentik (forward auth endpoint)
    │  Returns 200 (authenticated) or 302 (redirect to login)
    ▼
Upstream Service (Vikunja, Plane, etc.)
    │  Service receives X-Forwarded-User, X-Forwarded-Email headers
    ▼
Service authorizes via OIDC/OAuth2
```

### 2. Analytics Data Flow

```
Source Services (Vikunja API, Plane API, Firefly III API, Nextcloud CalDAV)
    │
    ▼ (n8n scheduled workflows, every 15min / hourly / daily)
n8n Workflows (API polling + transformation)
    │
    ▼
PostgreSQL analytics schema (lifeos_metrics database)
    │  tables: task_metrics, journal_metrics, calendar_metrics,
    │          financial_metrics, goal_metrics
    ▼
Grafana (PostgreSQL datasource)
    │
    ▼
Grafana Dashboards (Life Overview, Productivity, Finance, Goals)
```

### 3. Notification Flow

```
Trigger Source
  ├── n8n scheduled workflow (due date check)
  ├── n8n Vikunja webhook (task overdue)
  ├── n8n Plane webhook (milestone reached)
  └── n8n Firefly webhook (budget exceeded)
         │
         ▼
    n8n HTTP node → ntfy REST API
         │
         ▼
    ntfy server → push to ntfy mobile app / browser
```

### 4. Daily Dashboard Flow

```
Homepage (browser)
    ├── Widget: Vikunja API → today's tasks
    ├── Widget: Nextcloud CalDAV → upcoming events
    ├── Widget: Plane API → active epics
    ├── Widget: Firefly III API → monthly spending summary
    ├── Widget: Grafana → embedded productivity chart
    └── Widget: Trilium → recent journal entries (via API)
```

---

## Service Dependency Map

```
Authentik ◄─────────────────────────── All services (SSO)
PostgreSQL ◄────────────────────────── Vikunja, Plane, Firefly III, Nextcloud, n8n
Redis ◄─────────────────────────────── Nextcloud (cache/sessions), n8n (queue)
Traefik ◄───────────────────────────── All HTTP services (ingress)
n8n ────────────────────────────────► Vikunja API, Plane API, Firefly III API,
                                       Nextcloud CalDAV/API, Trilium API, ntfy API,
                                       PostgreSQL (analytics writes)
Grafana ────────────────────────────► PostgreSQL (analytics reads)
Homepage ───────────────────────────► All service APIs (read-only widgets)
```

---

## Storage Architecture

| Service | Storage Type | Size Estimate | Notes |
|---|---|---|---|
| PostgreSQL | PersistentVolume | 20Gi | Shared DB for all services |
| Redis | PersistentVolume | 2Gi | Cache and session store |
| TriliumNext | PersistentVolume | 10Gi | SQLite + attachments |
| Nextcloud | PersistentVolume | 50Gi+ | Files, calendar, contacts |
| Firefly III | Shared PostgreSQL | — | Uses shared PG |
| n8n | PersistentVolume | 5Gi | Workflow state, executions |
| Grafana | PersistentVolume | 2Gi | Dashboard state |
| ntfy | PersistentVolume | 1Gi | Message cache |
| Authentik | Shared PostgreSQL | — | Uses shared PG |

---

## Network Security

- All external traffic enters via Traefik with TLS (Let's Encrypt or internal CA).
- Authentik ForwardAuth middleware is applied globally on all IngressRoutes.
- Services communicate internally via Kubernetes ClusterIP services (no external exposure).
- Tailscale provides encrypted remote access without exposing ports to the internet.
- NetworkPolicies can be applied per-namespace to restrict lateral movement.
