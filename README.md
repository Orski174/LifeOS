# LifeOS — Self-Hosted Life Management Platform

> **Life, Managed.** A fully self-hosted, Kubernetes-native digital life management system.

LifeOS is an open-source infrastructure-as-code repository for deploying a complete personal productivity and life management platform on a self-hosted Kubernetes cluster.

> **Note:** a production deployment can live in a separate GitOps repo
> (for example FluxCD). The n8n workflow JSONs here are exported from such a
> deployment; their notification links use the placeholder `*.lifeos.home`
> domains, so point them at your own domains before importing. Also set the
> per-instance values: the `YOUR_*` Trilium parent note IDs and Plane epic
> label UUID, the Vikunja project and view IDs, and the GitLab sync's
> `PREFIX_MAP` (and its GitLab URL if you self-host GitLab). This repo
> remains the product: architecture, Helmfile deployment, docs, dashboards,
> and workflows.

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
│   ├── helmfile.yaml              # Helmfile — deploys all releases (including Authentik)
│   ├── secrets.yaml.example       # Kubernetes Secret manifest template
│   ├── helm/
│   │   └── values/                # Per-service Helm values (.yaml.gotmpl = templated)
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
- A wildcard DNS entry pointing to your cluster (e.g., `*.lifeos.home`)
- A default StorageClass providing persistent volumes

### 1. Configure your secrets

```bash
# Generate secrets manifests (recommended)
./scripts/generate-secrets.sh

# Apply namespace-local Kubernetes Secrets
kubectl apply -f kubernetes/secrets.yaml

# Create required pre-existing PVCs (Trilium)
kubectl apply -f kubernetes/trilium-pvc.yaml
```

> **Note:** `secrets.yaml` is gitignored — it will never be committed to the repository.
> Helm values consume these secrets via existing-secret references.

### 2. Deploy all services via Helmfile (idempotent)

```bash
cd kubernetes
helmfile apply
```

This single command will:
- Create all namespaces automatically
- Install Authentik SSO (if not already present)
- Deploy PostgreSQL, Redis, and all application services
- On subsequent runs, only apply changes (upgrade-or-install)

You can also deploy individual services:

```bash
helmfile apply -l name=vikunja   # Deploy only Vikunja
helmfile diff                     # Preview changes without applying
```

### 3. Import n8n workflows

- Open n8n (`https://n8n.lifeos.home`)
- Import each JSON file from `n8n/workflows/`
- Configure credentials for each workflow

### 4. Import Grafana dashboards

- Open Grafana (`https://grafana.lifeos.home`)
- Import each JSON file from `grafana/dashboards/`

### 5. Configure Homepage

- Copy files from `homepage/config/` to the Homepage config volume
- Adjust service URLs and API keys to match your deployment

---

## Local Testing with KinD

See [docs/kind-testing.md](docs/kind-testing.md) for a step-by-step guide to
deploying the full LifeOS stack into a local
[KinD (Kubernetes in Docker)](https://kind.sigs.k8s.io/) cluster, including:

- KinD cluster setup with host-port mapping
- Traefik ingress installation
- Automated Kubernetes secret and OIDC credential generation (`scripts/generate-secrets.sh`)
- Self-signed TLS certificate creation
- Helmfile deployment walkthrough
- Post-deploy Authentik OIDC configuration
- Troubleshooting guide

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
- Secrets are stored in namespace-local Kubernetes Secret resources from `kubernetes/secrets.yaml` (gitignored) — **no credentials are committed to the repository**.
- The `kubernetes/secrets.yaml.example` file documents all required Secret objects/keys.
- The `kubernetes/secrets/secrets.yaml.template` provides Kubernetes Secret object templates for alternative secret management (Sealed Secrets, External Secrets Operator, Vault).
- All services communicate within the cluster via internal ClusterIP services; only Traefik exposes external endpoints.

---

## Contributing

This is a personal infrastructure project, but PRs improving documentation, adding new workflow templates, or improving Helm values are welcome.

---

## License

MIT
