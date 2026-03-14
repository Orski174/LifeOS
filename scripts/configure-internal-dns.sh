#!/usr/bin/env bash
# Configure split-DNS inside Kubernetes so selected public LifeOS domains
# resolve to in-cluster services for pod-to-pod/backend traffic.
#
# Current mapping:
#   auth.lifeos.home -> Traefik Service ClusterIP
#
# Usage:
#   ./scripts/configure-internal-dns.sh

set -euo pipefail

TRAEFIK_NS="traefik"
TRAEFIK_SVC="traefik"
COREDNS_NS="kube-system"
COREDNS_CM="coredns"

traefik_ip="$(kubectl -n "${TRAEFIK_NS}" get svc "${TRAEFIK_SVC}" -o jsonpath='{.spec.clusterIP}')"
if [[ -z "${traefik_ip}" ]]; then
  echo "Failed to resolve Traefik Service ClusterIP." >&2
  exit 1
fi

tmpfile="$(mktemp)"
cat > "${tmpfile}" <<EOF
apiVersion: v1
kind: ConfigMap
metadata:
  name: ${COREDNS_CM}
  namespace: ${COREDNS_NS}
data:
  Corefile: |
    .:53 {
        errors
        health {
           lameduck 5s
        }
        ready
        kubernetes cluster.local in-addr.arpa ip6.arpa {
           pods insecure
           fallthrough in-addr.arpa ip6.arpa
           ttl 30
        }
        hosts {
           ${traefik_ip} auth.lifeos.home
           fallthrough
        }
        prometheus :9153
        forward . /etc/resolv.conf {
           max_concurrent 1000
        }
        cache 30 {
           disable success cluster.local
           disable denial cluster.local
        }
        loop
        reload
        loadbalance
    }
EOF

kubectl apply -f "${tmpfile}"
rm -f "${tmpfile}"

kubectl -n "${COREDNS_NS}" rollout restart deployment/coredns
kubectl -n "${COREDNS_NS}" rollout status deployment/coredns --timeout=120s

echo ""
echo "Internal DNS mapping configured:"
echo "  auth.lifeos.home -> ${traefik_ip}"
