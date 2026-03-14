# LifeOS — Local Testing with KinD

This tutorial walks through deploying the entire LifeOS stack into a local
[KinD (Kubernetes in Docker)](https://kind.sigs.k8s.io/) cluster for
development and testing purposes.

Authentik is not assumed to be pre-configured. The guide covers generating all
required OIDC client credentials upfront so the deployment proceeds end-to-end,
then provides step-by-step instructions for wiring those credentials into
Authentik after it is running.

---

## Table of Contents

1. [Prerequisites](#1-prerequisites)
2. [Create the KinD cluster](#2-create-the-kind-cluster)
3. [Install Traefik ingress controller](#3-install-traefik-ingress-controller)
4. [Set up local DNS](#4-set-up-local-dns)
5. [Generate all secrets (including OIDC)](#5-generate-all-secrets-including-oidc)
6. [Generate self-signed TLS certificates](#6-generate-self-signed-tls-certificates)
7. [Deploy with Helmfile](#7-deploy-with-helmfile)
8. [Verify the deployment](#8-verify-the-deployment)
9. [Configure Authentik post-deploy](#9-configure-authentik-post-deploy)
10. [Troubleshooting](#10-troubleshooting)
11. [Cleanup](#11-cleanup)

---

## 1. Prerequisites

Install the following tools before proceeding:

| Tool | Minimum version | Installation reference |
|---|---|---|
| Docker | 24.x | https://docs.docker.com/get-docker/ |
| KinD | 0.23+ | https://kind.sigs.k8s.io/docs/user/quick-start/#installation |
| kubectl | 1.26+ | https://kubernetes.io/docs/tasks/tools/ |
| Helm | 3.14+ | https://helm.sh/docs/intro/install/ |
| Helmfile | 0.165+ | https://helmfile.readthedocs.io/en/latest/#installation |
| openssl | (system) | ships with most Linux/macOS distributions |
| uuidgen | (system) | ships with most Linux/macOS distributions (`uuid-runtime` on Debian/Ubuntu) |

Verify each tool is available:

```bash
docker version
kind version
kubectl version --client
helm version
helmfile version
openssl version
uuidgen
```

---

## 2. Create the KinD cluster

KinD runs Kubernetes nodes as Docker containers. The cluster configuration below
maps host ports 80 and 443 to the control-plane node so Traefik can receive
traffic from your browser.

Create the cluster configuration file:

```bash
cat > /tmp/kind-lifeos.yaml <<'EOF'
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
name: lifeos
nodes:
  - role: control-plane
    kubeadmConfigPatches:
      - |
        kind: InitConfiguration
        nodeRegistration:
          kubeletExtraArgs:
            node-labels: "ingress-ready=true"
    extraPortMappings:
      - containerPort: 80
        hostPort: 80
        protocol: TCP
      - containerPort: 443
        hostPort: 443
        protocol: TCP
EOF
```

Create the cluster:

```bash
kind create cluster --config /tmp/kind-lifeos.yaml
```

Verify the cluster is running:

```bash
kubectl cluster-info --context kind-lifeos
kubectl get nodes
```

Expected output:

```
NAME                   STATUS   ROLES           AGE   VERSION
lifeos-control-plane   Ready    control-plane   30s   v1.30.x
```

---

## 3. Install Traefik ingress controller

Add the Traefik Helm repository and install it with settings appropriate for
KinD (host-port binding, node selector, and tolerations for the control-plane
node):

```bash
helm repo add traefik https://traefik.github.io/charts
helm repo update
```

```bash
helm install traefik traefik/traefik \
  --namespace traefik \
  --create-namespace \
  --version "28.3.0" \
  --set deployment.replicas=1 \
  --set service.type=NodePort \
  --set ports.web.hostPort=80 \
  --set ports.websecure.hostPort=443 \
  --set nodeSelector."ingress-ready"=true \
  --set tolerations[0].key=node-role.kubernetes.io/control-plane \
  --set tolerations[0].operator=Equal \
  --set tolerations[0].effect=NoSchedule \
  --set tolerations[1].key=node-role.kubernetes.io/master \
  --set tolerations[1].operator=Equal \
  --set tolerations[1].effect=NoSchedule
```

Wait for Traefik to become ready:

```bash
kubectl rollout status deployment/traefik -n traefik
```

Verify Traefik is listening:

```bash
curl -sk https://localhost/ | head -5
# Expected: Traefik default backend (404 page)
```

Apply the Traefik IngressRoute CRDs and LifeOS middleware definitions:

```bash
kubectl apply -f kubernetes/ingress/ingressroutes.yaml
```

> **Note:** Some IngressRoutes reference services and TLS secrets that do not
> yet exist. This is expected at this stage; Traefik will silently ignore
> unresolved routes until the backend services come up.

---

## 4. Set up local DNS

Add the following entries to `/etc/hosts` so your browser can resolve
`*.lifeos.home` to `localhost`:

```bash
sudo tee -a /etc/hosts <<'EOF'

# LifeOS local KinD cluster
127.0.0.1  lifeos.home
127.0.0.1  auth.lifeos.home
127.0.0.1  tasks.lifeos.home
127.0.0.1  plane.lifeos.home
127.0.0.1  notes.lifeos.home
127.0.0.1  calendar.lifeos.home
127.0.0.1  finance.lifeos.home
127.0.0.1  finance-import.lifeos.home
127.0.0.1  automation.lifeos.home
127.0.0.1  grafana.lifeos.home
127.0.0.1  notify.lifeos.home
EOF
```

Verify DNS resolution:

```bash
ping -c 1 auth.lifeos.home
# Should resolve to 127.0.0.1
```

---

## 5. Generate all secrets (including OIDC)

LifeOS uses a local `kubernetes/secrets.yaml` file (gitignored) containing
Kubernetes `Secret` manifests. A script is provided to generate every required
value automatically.

### Run the generator script

```bash
chmod +x scripts/generate-secrets.sh
./scripts/generate-secrets.sh
```

The script:

1. Generates cryptographically random passwords for every PostgreSQL database,
   Redis, and application secret using `openssl rand`.
2. Generates **OIDC client IDs** (UUIDs) and **OIDC client secrets** (random
  base64 strings) for Vikunja and Grafana.
3. Generates Authentik bootstrap credentials (secret key, admin password, API
   token, and admin email).
4. Writes a fully populated `kubernetes/secrets.yaml`.
5. You apply those secrets with `kubectl apply -f kubernetes/secrets.yaml`.
6. Prints a summary of the OIDC and bootstrap credentials to the terminal —
   **record these values**, as you will enter them into Authentik in
   [step 9](#9-configure-authentik-post-deploy).

### What the generated OIDC values mean

The OIDC `client_id` and `client_secret` pairs are **pre-generated
placeholders** — you are choosing the credentials that Authentik will be
configured to accept, rather than letting Authentik generate them for you. This
approach lets the entire stack deploy without a running Authentik instance; the
OIDC-dependent services (Vikunja, Grafana) will start up but will report
authentication errors until you complete [step 9](#9-configure-authentik-post-deploy).

### Manual generation (alternative)

If you prefer to fill in `kubernetes/secrets.yaml` by hand, copy the example
template and generate each value individually:

```bash
cp kubernetes/secrets.yaml.example kubernetes/secrets.yaml

# Passwords / keys
openssl rand -base64 32   # use for most password fields
openssl rand -base64 60   # use for authentik_secret_key (longer key)

# OIDC client IDs (UUID format)
uuidgen | tr '[:upper:]' '[:lower:]'

# OIDC client secrets
openssl rand -base64 32

# Then apply the manifest
kubectl apply -f kubernetes/secrets.yaml
```

---

## 6. Generate self-signed TLS certificates

The IngressRoutes in `kubernetes/ingress/ingressroutes.yaml` reference
per-service TLS secrets. This step creates a single wildcard self-signed
certificate for `*.lifeos.home` and creates the required Kubernetes TLS secrets
in each namespace.

### Generate the certificate

```bash
mkdir -p /tmp/lifeos-certs && cd /tmp/lifeos-certs

# Generate a private key and self-signed certificate for *.lifeos.home
openssl req -x509 -nodes -newkey rsa:4096 -days 365 \
  -keyout lifeos.key \
  -out lifeos.crt \
  -subj "/CN=*.lifeos.home/O=LifeOS Local" \
  -addext "subjectAltName=DNS:lifeos.home,DNS:*.lifeos.home"
```

### Create namespaces (if not yet created by Helmfile)

```bash
kubectl apply -f kubernetes/namespaces.yaml
```

### Create TLS secrets in each namespace

Each IngressRoute references a specific `secretName`. Create all of them now:

```bash
# Mapping: namespace -> secret names used in that namespace
declare -A TLS_SECRETS=(
  # lifeos-core
  [lifeos-core]="auth-lifeos-home-tls lifeos-home-tls"
  # lifeos-productivity
  [lifeos-productivity]="tasks-lifeos-home-tls plane-lifeos-home-tls notes-lifeos-home-tls"
  # lifeos-calendar
  [lifeos-calendar]="calendar-lifeos-home-tls"
  # lifeos-finance
  [lifeos-finance]="finance-lifeos-home-tls finance-import-lifeos-home-tls"
  # lifeos-automation
  [lifeos-automation]="automation-lifeos-home-tls"
  # lifeos-analytics
  [lifeos-analytics]="grafana-lifeos-home-tls"
  # lifeos-notify
  [lifeos-notify]="notify-lifeos-home-tls"
)

for ns in "${!TLS_SECRETS[@]}"; do
  for secret in ${TLS_SECRETS[$ns]}; do
    kubectl create secret tls "${secret}" \
      --namespace "${ns}" \
      --cert /tmp/lifeos-certs/lifeos.crt \
      --key  /tmp/lifeos-certs/lifeos.key \
      --dry-run=client -o yaml | kubectl apply -f -
  done
done
```

> **Tip:** The `--dry-run=client -o yaml | kubectl apply -f -` pattern makes
> the command idempotent — safe to re-run if you need to regenerate the
> certificate.

### Trust the certificate in your browser (optional but recommended)

Add `lifeos.crt` to your OS / browser trust store to avoid TLS warnings:

```bash
# macOS
sudo security add-trusted-cert -d -r trustRoot \
  -k /Library/Keychains/System.keychain /tmp/lifeos-certs/lifeos.crt

# Ubuntu / Debian
sudo cp /tmp/lifeos-certs/lifeos.crt /usr/local/share/ca-certificates/lifeos.crt
sudo update-ca-certificates
```

---

## 7. Deploy with Helmfile

### Full deployment

```bash
kubectl apply -f kubernetes/secrets.yaml
cd kubernetes
helmfile apply
```

Helmfile respects the `needs:` dependency declarations in
`kubernetes/helmfile.yaml` and installs releases in the correct order:

1. `postgresql` and `redis` (lifeos-storage)
2. `authentik` (lifeos-core) — waits for PostgreSQL and Redis
3. `vikunja`, `plane`, `trilium` (lifeos-productivity)
4. `nextcloud` (lifeos-calendar)
5. `firefly-iii`, `firefly-iii-importer` (lifeos-finance)
6. `n8n` (lifeos-automation)
7. `grafana` (lifeos-analytics)
8. `ntfy` (lifeos-notify)
9. `homepage` (lifeos-core)

The full deploy can take 5–15 minutes on first run as container images are
pulled. The `helmDefaults.timeout: 600` in `kubernetes/helmfile.yaml` gives
each release up to ten minutes to reach a ready state.

### Watch pods come up

Open a second terminal and run:

```bash
watch -n 5 kubectl get pods -A
```

Or check a specific namespace:

```bash
kubectl get pods -n lifeos-storage -w
kubectl get pods -n lifeos-core -w
```

### Deploy individual services

If your machine has limited resources, you can deploy services one at a time:

```bash
# Always deploy storage first
helmfile apply -l name=postgresql
helmfile apply -l name=redis

# Then SSO
helmfile apply -l name=authentik

# Then individual applications
helmfile apply -l name=vikunja
helmfile apply -l name=grafana
# etc.
```

Preview changes before applying:

```bash
helmfile diff
```

---

## 8. Verify the deployment

### Check pod status across all namespaces

```bash
kubectl get pods -A --field-selector=status.phase!=Running,status.phase!=Succeeded
# Should return no results when everything is healthy
```

```bash
# Full pod listing
kubectl get pods -n lifeos-storage
kubectl get pods -n lifeos-core
kubectl get pods -n lifeos-productivity
kubectl get pods -n lifeos-calendar
kubectl get pods -n lifeos-finance
kubectl get pods -n lifeos-automation
kubectl get pods -n lifeos-analytics
kubectl get pods -n lifeos-notify
```

### Check persistent volume claims

```bash
kubectl get pvc -A
# All PVCs should show STATUS=Bound
```

### Check services

```bash
kubectl get svc -A
```

### Verify Traefik routing with curl

```bash
# Authentik login page (self-signed cert — use -k)
curl -sk https://auth.lifeos.home/ | grep -i "authentik\|<title>"

# Vikunja
curl -sk https://tasks.lifeos.home/ | grep -i "<title>"

# Grafana
curl -sk https://grafana.lifeos.home/ | grep -i "<title>"
```

### Access services in the browser

| Service | URL |
|---|---|
| Homepage (dashboard) | https://lifeos.home |
| Authentik (SSO) | https://auth.lifeos.home |
| Vikunja (tasks) | https://tasks.lifeos.home |
| Plane (projects) | https://plane.lifeos.home |
| TriliumNext (notes) | https://notes.lifeos.home |
| Nextcloud (calendar) | https://calendar.lifeos.home |
| Firefly III (finance) | https://finance.lifeos.home |
| Firefly Importer | https://finance-import.lifeos.home |
| n8n (automation) | https://automation.lifeos.home |
| Grafana (analytics) | https://grafana.lifeos.home |
| ntfy (notifications) | https://notify.lifeos.home |

> All services behind the Authentik forward-auth middleware will redirect to
> `auth.lifeos.home` for login until Authentik is configured. Complete
> [step 9](#9-configure-authentik-post-deploy) to enable SSO.

---

## 9. Configure Authentik post-deploy

Authentik must be configured to create the OIDC providers that the applications
expect. The client IDs and client secrets you use here **must exactly match**
the values generated in [step 5](#5-generate-all-secrets-including-oidc) and
stored in `kubernetes/secrets.yaml`.

### 9.1 Log in to Authentik

1. Open https://auth.lifeos.home in your browser.
2. Log in with the bootstrap credentials from `kubernetes/secrets.yaml`:
   - **Username:** the email address in `authentik_bootstrap_email`
     (default: `admin@lifeos.home`)
   - **Password:** the value of `authentik_bootstrap_password`

### 9.2 Create OAuth2/OIDC providers

Repeat the steps below for each service: **Vikunja**, **Plane**, and **Grafana**.

In the Authentik admin interface:

1. Navigate to **Applications → Providers**.
2. Click **Create**.
3. Select **OAuth2/OpenID Connect Provider** and click **Next**.
4. Fill in the fields as shown in the table below.
5. Click **Finish**.

#### Vikunja provider

| Field | Value |
|---|---|
| Name | `vikunja` |
| Client type | Confidential |
| Client ID | value of `VIKUNJA_AUTH_OPENID_PROVIDERS_0_CLIENTID` in secret `lifeos-productivity-secrets` |
| Client Secret | value of `VIKUNJA_AUTH_OPENID_PROVIDERS_0_CLIENTSECRET` in secret `lifeos-productivity-secrets` |
| Redirect URIs | `https://tasks.lifeos.home/auth/openid/authentik` |
| Signing Key | (select the default `authentik Self-signed Certificate`) |

#### Plane provider

Plane OIDC is currently configured in the Plane UI (`/god-mode/`) after first
login and is not pre-wired in Helm values.

Use your own generated credentials in Authentik and mirror them in Plane UI.

#### Grafana provider

| Field | Value |
|---|---|
| Name | `grafana` |
| Client type | Confidential |
| Client ID | value of `grafana-oidc-client-id` in secret `lifeos-analytics-secrets` |
| Client Secret | value of `grafana-oidc-client-secret` in secret `lifeos-analytics-secrets` |
| Redirect URIs | `https://grafana.lifeos.home/login/generic_oauth` |
| Signing Key | (select the default `authentik Self-signed Certificate`) |

### 9.3 Create Authentik Applications

For each provider created above, create a corresponding Authentik Application:

1. Navigate to **Applications → Applications**.
2. Click **Create**.
3. Fill in the fields:

| Field | Vikunja | Plane | Grafana |
|---|---|---|---|
| Name | `Vikunja` | `Plane` | `Grafana` |
| Slug | `vikunja` | `plane` | `grafana` |
| Provider | `vikunja` (created above) | `plane` | `grafana` |
| Launch URL | `https://tasks.lifeos.home` | `https://plane.lifeos.home` | `https://grafana.lifeos.home` |

4. Click **Create**.

### 9.4 Create the Traefik forward-auth Outpost

The `authentik-forwardauth` Traefik middleware defined in
`kubernetes/ingress/ingressroutes.yaml` calls:

```
http://authentik-server.lifeos-core.svc.cluster.local/outpost.goauthentik.io/auth/traefik
```

This endpoint is served by an Authentik Outpost. An embedded outpost is created
automatically, but you should verify it is configured correctly:

1. Navigate to **Applications → Outposts**.
2. Locate the `authentik Embedded Outpost` (created automatically on startup).
3. Click **Edit** and ensure the outpost type is **Proxy**.
4. Under **Applications**, add all three applications: Vikunja, Plane, Grafana.
5. Click **Update**.

Authentik will push the updated configuration to the outpost within a few
seconds. Services behind the Traefik forward-auth middleware will now
authenticate via Authentik.

### 9.5 Verify OIDC login

1. Open https://tasks.lifeos.home — you should be redirected to Authentik.
2. Log in with your Authentik account.
3. You should be redirected back to Vikunja, now logged in.

Repeat for Plane and Grafana.

---

## 10. Troubleshooting

### PVCs stuck in Pending state

KinD does not include a default StorageClass by default in all versions.
Verify a default StorageClass exists:

```bash
kubectl get storageclass
# Look for "(default)" annotation
```

If none exists, install the KinD local-path provisioner:

```bash
kubectl apply -f https://raw.githubusercontent.com/rancher/local-path-provisioner/master/deploy/local-path-storage.yaml
kubectl patch storageclass local-path \
  -p '{"metadata": {"annotations":{"storageclass.kubernetes.io/is-default-class":"true"}}}'
```

### ImagePullBackOff

Check which image is failing:

```bash
kubectl describe pod <pod-name> -n <namespace> | grep -A 5 "Events:"
```

On slow connections, large images (Authentik, Nextcloud, Plane) can time out.
Increase the Helmfile timeout in `kubernetes/helmfile.yaml`:

```yaml
helmDefaults:
  timeout: 1200  # 20 minutes
```

Or pre-pull the image manually:

```bash
docker pull ghcr.io/goauthentik/server:2024.12.3
kind load docker-image ghcr.io/goauthentik/server:2024.12.3 --name lifeos
```

### Authentik is not reachable

1. Confirm the Authentik pods are running:
   ```bash
   kubectl get pods -n lifeos-core -l app.kubernetes.io/name=authentik
   ```
2. Check Authentik server logs:
   ```bash
   kubectl logs -n lifeos-core -l app.kubernetes.io/component=server --tail=50
   ```
3. Verify the IngressRoute is present:
   ```bash
   kubectl get ingressroute -n lifeos-core
   ```

### OIDC redirect loops

This happens when the client ID or client secret in Kubernetes Secrets does not
match what is configured in Authentik. Double-check:

```bash
kubectl get secret lifeos-productivity-secrets -n lifeos-productivity -o yaml | grep -E "VIKUNJA_AUTH_OPENID_PROVIDERS_0_CLIENT(ID|SECRET)"
kubectl get secret lifeos-analytics-secrets -n lifeos-analytics -o yaml | grep -E "grafana-oidc-client-(id|secret)"
```

Compare these values with the Authentik provider configuration under
**Applications → Providers → (provider name)**.

### Pods resolve auth.lifeos.home to 127.0.0.1

If OIDC logins fail from in-cluster apps (for example Grafana or Vikunja) and
logs show connection errors to `auth.lifeos.home`, check pod DNS:

```bash
kubectl exec -n lifeos-analytics deploy/grafana -- getent hosts auth.lifeos.home
```

If this returns `127.0.0.1`, your host `/etc/hosts` mapping leaked into cluster
DNS upstream resolution. Configure split-DNS in CoreDNS so pods resolve
`auth.lifeos.home` to Traefik's ClusterIP:

```bash
./scripts/configure-internal-dns.sh
```

Re-test resolution from a pod:

```bash
kubectl exec -n lifeos-analytics deploy/grafana -- getent hosts auth.lifeos.home
```

Expected result: an in-cluster IP (not `127.0.0.1`).

### TLS certificate errors in the browser

The self-signed certificate generated in [step 6](#6-generate-self-signed-tls-certificates)
will show a browser warning unless you add it to your trust store. To suppress
warnings temporarily, visit the HTTPS URL and click **Advanced → Proceed**.

Alternatively, install [mkcert](https://github.com/FiloSottile/mkcert) and
regenerate the certificate:

```bash
mkcert -install
mkcert "*.lifeos.home" lifeos.home
```

Then re-create the Kubernetes TLS secrets using the new files.

### Resource limits — cluster running out of memory

The full LifeOS stack is resource-intensive. On a development machine with
limited RAM (under 16 GB), consider deploying only the services you need:

```bash
# Minimal set: storage + auth + one or two apps
helmfile apply -l name=postgresql
helmfile apply -l name=redis
helmfile apply -l name=authentik
helmfile apply -l name=vikunja
```

Reduce resource requests by overriding values in `kubernetes/helm/values/`:

```yaml
# Example: reduce postgresql memory request
primary:
  resources:
    requests:
      memory: "256Mi"
    limits:
      memory: "512Mi"
```

### Helmfile errors: missing Plane secrets keys

If you see startup failures in Plane components related to missing environment
variables or credentials, your namespace secrets likely need regeneration.

**Solution:** Regenerate secrets to include the new Plane keys:

```bash
./scripts/generate-secrets.sh
```

Then re-apply secrets and redeploy Plane:

```bash
kubectl apply -f kubernetes/secrets.yaml
cd kubernetes && helmfile apply -l name=plane
```

- `plane_oidc_client_id` (OIDC is now configured via Plane admin UI)
- `plane_oidc_client_secret`

### Helmfile errors: "no matches for kind IngressRoute"

Traefik must be installed (and its CRDs registered) before applying
`kubernetes/ingress/ingressroutes.yaml`. Verify:

```bash
kubectl get crd | grep traefik
# Should list ingressroutes.traefik.io, middlewares.traefik.io, etc.
```

If Traefik CRDs are missing, re-install Traefik as described in
[step 3](#3-install-traefik-ingress-controller).

### Traefik error: middleware is not in the IngressRoute namespace

If Traefik logs show errors like:

```text
Failed to create middleware keys error="middleware lifeos-core/authentik-forwardauth is not in the IngressRoute namespace ..."
```

Traefik is rejecting cross-namespace middleware references.

LifeOS now defines `authentik-forwardauth` in each application namespace, so
IngressRoutes use namespace-local middleware by name.

Re-apply ingress resources:

```bash
kubectl apply -f kubernetes/ingress/ingressroutes.yaml
```

Alternative: if you prefer a single shared middleware in `lifeos-core`, enable
Traefik CRD cross-namespace support (`providers.kubernetesCRD.allowCrossNamespace=true`).

---

## 11. Cleanup

Remove all Helm releases but keep the cluster:

```bash
cd kubernetes
helmfile destroy
```

Delete the entire KinD cluster (including all data):

```bash
kind delete cluster --name lifeos
```

Remove the `/etc/hosts` entries added in [step 4](#4-set-up-local-dns):

```bash
sudo sed -i '/# LifeOS local KinD cluster/,/notify\.lifeos\.home/d' /etc/hosts
```

Remove the generated secrets file:

```bash
rm -f kubernetes/secrets.yaml
```

---

## Related documentation

- [Architecture overview](architecture.md)
- [Full stack rationale](stack.md)
- [Automation workflows](workflows.md)
- [Analytics layer design](analytics.md)
- [KinD documentation](https://kind.sigs.k8s.io/)
- [Authentik documentation](https://docs.goauthentik.io/)
- [Helmfile documentation](https://helmfile.readthedocs.io/)
