# LifeOS — Self-Hosted Life Management Platform

> **Life, Managed.** A fully self-hosted, Kubernetes-native digital life management system.

LifeOS is an open-source infrastructure-as-code repository for deploying a complete personal productivity and life management platform on a self-hosted Kubernetes cluster.

---

## Overview

LifeOS combines best-in-class open-source tools into a cohesive, integrated system covering every aspect of personal productivity:

| Domain | Tool | Purpose |
|---|---|---|
| Knowledge & Journal | TriliumNext Notes | Daily journaling, notes, wikis |
| Tasks & Projects | Vikunja | Task management, kanban, sprints |
| Long-term Goals | Plane | Epics, milestones, roadmaps |
| Calendar & Reminders | Nextcloud | Calendar (CalDAV), contacts (CardDAV), reminders |
| Notifications | ntfy | Push notifications to any device |
| Unified Dashboard | Homepage | Life command center |
| Automation | n8n | Workflow automation and integrations |
| Personal Finance | Firefly III | Budgeting, expenses, financial goals |
| Analytics | Grafana + PostgreSQL | Life analytics dashboards |
| SSO | Authentik | Single sign-on across all services |

---

## Repository Structure

```
LifeOS/
├── docs/                          # Architecture, design docs, and workflow guides
│   ├── architecture.md            # Full system architecture and data flow diagrams
│   ├── stack.md                   # Stack selection rationale
│   ├── workflows.md               # Daily, weekly, and monthly routines
│   └── analytics.md               # Analytics layer design
├── kubernetes/                    # All Kubernetes deployment manifests
│   ├── namespaces.yaml            # Namespace definitions
│   ├── helmfile.yaml              # Helmfile — deploys all releases
│   ├── helm/
│   │   └── values/                # Per-service Helm values overrides
│   ├── ingress/                   # Traefik IngressRoute configs
│   └── secrets/                   # ExternalSecret / secret templates
├── n8n/
│   └── workflows/                 # n8n automation workflow JSON exports
├── grafana/
│   ├── dashboards/                # Grafana dashboard JSON configs
│   └── datasources/               # Datasource provisioning configs
└── homepage/
    └── config/                    # Homepage dashboard configuration files
```

---

## Quick Start

### Prerequisites

- Kubernetes cluster (1.26+)
- [Helmfile](https://helmfile.readthedocs.io/) installed
- [Helm](https://helm.sh/) v3 installed
- Traefik ingress controller deployed
- Authentik SSO deployed
- A wildcard DNS entry pointing to your cluster (e.g., `*.lifeos.home`)
- A default StorageClass providing persistent volumes

### 1. Configure your domain and secrets

```bash
# Copy and edit the environment values
cp kubernetes/helm/values/common-values.example.yaml kubernetes/helm/values/common-values.yaml
# Edit domain, credentials, and storage class names
```

### 2. Create namespaces

```bash
kubectl apply -f kubernetes/namespaces.yaml
```

### 3. Create secrets

```bash
# Apply sealed secrets or external secrets as appropriate for your setup
kubectl apply -f kubernetes/secrets/
```

### 4. Deploy all services via Helmfile

```bash
cd kubernetes
helmfile apply
```

### 5. Import n8n workflows

- Open n8n (`https://n8n.lifeos.home`)
- Import each JSON file from `n8n/workflows/`
- Configure credentials for each workflow

### 6. Import Grafana dashboards

- Open Grafana (`https://grafana.lifeos.home`)
- Import each JSON file from `grafana/dashboards/`

### 7. Configure Homepage

- Copy files from `homepage/config/` to the Homepage config volume
- Adjust service URLs and API keys to match your deployment

---

## Architecture

See [docs/architecture.md](docs/architecture.md) for the full architecture diagram and data-flow documentation.

---

## Workflows

See [docs/workflows.md](docs/workflows.md) for the recommended daily, weekly, and monthly productivity routines.

---

## Analytics

See [docs/analytics.md](docs/analytics.md) for the analytics layer design and Grafana dashboard structure.

---

## Stack Decision

See [docs/stack.md](docs/stack.md) for rationale behind each tool selection.

---

## Security Notes

- All services are protected behind Authentik SSO using OAuth2/OIDC forward auth via Traefik middleware.
- Secrets should be managed using your cluster's secret management solution (Sealed Secrets, External Secrets Operator, Vault, etc.).
- The provided `kubernetes/secrets/` templates use a placeholder pattern — **never commit real credentials**.
- All services communicate within the cluster via internal ClusterIP services; only Traefik exposes external endpoints.

---

## Contributing

This is a personal infrastructure project, but PRs improving documentation, adding new workflow templates, or improving Helm values are welcome.

---

## License

MIT
