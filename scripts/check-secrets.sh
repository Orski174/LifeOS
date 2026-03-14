#!/usr/bin/env bash
# LifeOS — Kubernetes Secret Reference Validator
#
# Validates that all secrets/keys referenced by Helm values exist in-cluster.
# Optionally checks local kubernetes/secrets.yaml for placeholder values.
#
# Usage:
#   ./scripts/check-secrets.sh
#   ./scripts/check-secrets.sh --manifest /path/to/secrets.yaml
#   ./scripts/check-secrets.sh --skip-cluster

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MANIFEST_PATH="${REPO_ROOT}/kubernetes/secrets.yaml"
SKIP_CLUSTER=false

while [[ $# -gt 0 ]]; do
  case "$1" in
    --manifest)
      MANIFEST_PATH="$2"
      shift 2
      ;;
    --skip-cluster)
      SKIP_CLUSTER=true
      shift
      ;;
    -h|--help)
      cat <<'EOF'
Usage:
  ./scripts/check-secrets.sh [--manifest PATH] [--skip-cluster]

Options:
  --manifest PATH   Path to local secrets manifest to scan for CHANGEME placeholders.
                    Default: kubernetes/secrets.yaml
  --skip-cluster    Skip in-cluster validation (only run local manifest checks).
EOF
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

# namespace|secret|key
REQUIRED_KEYS=(
  "lifeos-storage|lifeos-storage-secrets|postgres-password"
  "lifeos-storage|lifeos-storage-secrets|redis-password"
  "lifeos-storage|lifeos-storage-secrets|vikunja_db_password"
  "lifeos-storage|lifeos-storage-secrets|plane_db_password"
  "lifeos-storage|lifeos-storage-secrets|nextcloud_db_password"
  "lifeos-storage|lifeos-storage-secrets|firefly_db_password"
  "lifeos-storage|lifeos-storage-secrets|n8n_db_password"
  "lifeos-storage|lifeos-storage-secrets|authentik_db_password"
  "lifeos-storage|lifeos-storage-secrets|analytics_db_password"

  "lifeos-core|lifeos-core-secrets|AUTHENTIK_SECRET_KEY"
  "lifeos-core|lifeos-core-secrets|AUTHENTIK_BOOTSTRAP_PASSWORD"
  "lifeos-core|lifeos-core-secrets|AUTHENTIK_BOOTSTRAP_TOKEN"
  "lifeos-core|lifeos-core-secrets|AUTHENTIK_BOOTSTRAP_EMAIL"
  "lifeos-core|lifeos-core-secrets|AUTHENTIK_POSTGRESQL__HOST"
  "lifeos-core|lifeos-core-secrets|AUTHENTIK_POSTGRESQL__PORT"
  "lifeos-core|lifeos-core-secrets|AUTHENTIK_POSTGRESQL__NAME"
  "lifeos-core|lifeos-core-secrets|AUTHENTIK_POSTGRESQL__USER"
  "lifeos-core|lifeos-core-secrets|AUTHENTIK_POSTGRESQL__PASSWORD"
  "lifeos-core|lifeos-core-secrets|AUTHENTIK_REDIS__HOST"
  "lifeos-core|lifeos-core-secrets|AUTHENTIK_REDIS__PASSWORD"

  "lifeos-productivity|lifeos-productivity-secrets|VIKUNJA_DATABASE_PASSWORD"
  "lifeos-productivity|lifeos-productivity-secrets|VIKUNJA_SERVICE_JWTSECRET"
  "lifeos-productivity|lifeos-productivity-secrets|VIKUNJA_AUTH_OPENID_PROVIDERS_0_CLIENTID"
  "lifeos-productivity|lifeos-productivity-secrets|VIKUNJA_AUTH_OPENID_PROVIDERS_0_CLIENTSECRET"

  "lifeos-productivity|plane-rabbitmq-secrets|RABBITMQ_DEFAULT_USER"
  "lifeos-productivity|plane-rabbitmq-secrets|RABBITMQ_DEFAULT_PASS"

  "lifeos-productivity|plane-doc-store-secrets|FILE_SIZE_LIMIT"
  "lifeos-productivity|plane-doc-store-secrets|AWS_S3_BUCKET_NAME"
  "lifeos-productivity|plane-doc-store-secrets|USE_MINIO"
  "lifeos-productivity|plane-doc-store-secrets|MINIO_ROOT_USER"
  "lifeos-productivity|plane-doc-store-secrets|MINIO_ROOT_PASSWORD"
  "lifeos-productivity|plane-doc-store-secrets|AWS_ACCESS_KEY_ID"
  "lifeos-productivity|plane-doc-store-secrets|AWS_SECRET_ACCESS_KEY"
  "lifeos-productivity|plane-doc-store-secrets|AWS_S3_ENDPOINT_URL"

  "lifeos-productivity|plane-app-secrets|SECRET_KEY"
  "lifeos-productivity|plane-app-secrets|LIVE_SERVER_SECRET_KEY"
  "lifeos-productivity|plane-app-secrets|REDIS_URL"
  "lifeos-productivity|plane-app-secrets|DATABASE_URL"
  "lifeos-productivity|plane-app-secrets|AMQP_URL"

  "lifeos-productivity|plane-live-secrets|LIVE_SERVER_SECRET_KEY"
  "lifeos-productivity|plane-live-secrets|REDIS_URL"

  "lifeos-calendar|lifeos-calendar-secrets|nextcloud-admin-username"
  "lifeos-calendar|lifeos-calendar-secrets|nextcloud-admin-password"
  "lifeos-calendar|lifeos-calendar-secrets|nextcloud-db-username"
  "lifeos-calendar|lifeos-calendar-secrets|nextcloud-db-password"
  "lifeos-calendar|lifeos-calendar-secrets|redis-password"

  "lifeos-finance|lifeos-finance-secrets|APP_KEY"
  "lifeos-finance|lifeos-finance-secrets|DB_PASSWORD"
  "lifeos-finance|lifeos-finance-secrets|accessToken"

  "lifeos-automation|lifeos-automation-secrets|n8n-db-password"
  "lifeos-automation|lifeos-automation-secrets|n8n-encryption-key"
  "lifeos-automation|lifeos-automation-secrets|redis-password"

  "lifeos-analytics|lifeos-analytics-secrets|admin-user"
  "lifeos-analytics|lifeos-analytics-secrets|admin-password"
  "lifeos-analytics|lifeos-analytics-secrets|grafana-oidc-client-id"
  "lifeos-analytics|lifeos-analytics-secrets|grafana-oidc-client-secret"
  "lifeos-analytics|lifeos-analytics-secrets|analytics-db-password"
)

failures=0

check_manifest_placeholders() {
  if [[ ! -f "${MANIFEST_PATH}" ]]; then
    echo "[WARN] Local manifest not found: ${MANIFEST_PATH}"
    return 0
  fi

  if grep -n "CHANGEME_" "${MANIFEST_PATH}" >/dev/null; then
    echo "[FAIL] Placeholder values found in ${MANIFEST_PATH}"
    grep -n "CHANGEME_" "${MANIFEST_PATH}" | sed 's/^/[INFO] /'
    failures=$((failures + 1))
  else
    echo "[PASS] No CHANGEME placeholders in ${MANIFEST_PATH}"
  fi
}

check_cluster_secret() {
  local namespace="$1"
  local secret="$2"
  local key="$3"

  if ! kubectl get secret "${secret}" -n "${namespace}" >/dev/null 2>&1; then
    echo "[FAIL] Missing secret: ${namespace}/${secret}"
    failures=$((failures + 1))
    return
  fi

  local has_key
  has_key="$(kubectl get secret "${secret}" -n "${namespace}" -o go-template='{{if index .data "'"${key}"'"}}yes{{end}}' 2>/dev/null || true)"
  if [[ "${has_key}" != "yes" ]]; then
    echo "[FAIL] Missing key: ${namespace}/${secret} -> ${key}"
    failures=$((failures + 1))
    return
  fi

  echo "[PASS] ${namespace}/${secret} has key ${key}"
}

check_manifest_placeholders

if [[ "${SKIP_CLUSTER}" == false ]]; then
  if ! command -v kubectl >/dev/null 2>&1; then
    echo "[FAIL] kubectl not found in PATH"
    failures=$((failures + 1))
  else
    echo "[INFO] Validating in-cluster secrets and keys"
    for tuple in "${REQUIRED_KEYS[@]}"; do
      IFS='|' read -r ns secret key <<<"${tuple}"
      check_cluster_secret "${ns}" "${secret}" "${key}"
    done
  fi
else
  echo "[INFO] Skipping in-cluster checks (--skip-cluster)"
fi

if [[ ${failures} -gt 0 ]]; then
  echo ""
  echo "Validation completed with ${failures} failure(s)."
  exit 1
fi

echo ""
echo "All secret checks passed."
