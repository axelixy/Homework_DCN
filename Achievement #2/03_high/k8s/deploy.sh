#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")"

namespace=student-22
ingress_class=${INGRESS_CLASS:-}
if [[ -n "$ingress_class" ]]; then
  if [[ ! "$ingress_class" =~ ^[a-z0-9]([-a-z0-9.]*[a-z0-9])?$ ]]; then
    printf 'Invalid INGRESS_CLASS name\n' >&2
    exit 1
  fi
  kubectl get ingressclass "$ingress_class" >/dev/null
fi
kubectl get namespace "$namespace" >/dev/null
kubectl get node node-22 >/dev/null

# Keep the same credentials on repeated deployments: the database persists.
if ! kubectl get secret achievement2-db-credentials -n "$namespace" >/dev/null 2>&1; then
  umask 077
  secret_dir=$(mktemp -d)
  trap 'rm -f -- "$secret_dir/password"; rmdir -- "$secret_dir"' EXIT
  od -An -N32 -tx1 /dev/urandom | tr -d ' \n' > "$secret_dir/password"
  kubectl create secret generic achievement2-db-credentials -n "$namespace" \
    --from-literal=username=numbers \
    --from-file=password="$secret_dir/password"
fi

kubectl apply -f configmap.yaml -f postgres.yaml
kubectl rollout status deployment/achievement2-postgres -n "$namespace" --timeout=300s

kubectl apply -f deployment.yaml -f service.yaml
kubectl rollout status deployment/achievement2-app -n "$namespace" --timeout=300s

if [[ -n "$ingress_class" ]]; then
  kubectl patch --local=true -f ingress.yaml --type=merge \
    -p "{\"spec\":{\"ingressClassName\":\"$ingress_class\"}}" -o yaml \
    | kubectl apply -f -
else
  printf '\nIngress pending: the teacher installs the shared controller.\n'
  printf 'Then run: INGRESS_CLASS=<class-name> bash deploy.sh\n'
fi
kubectl get pods,services,ingresses -n "$namespace"

app_ip=$(kubectl get service achievement2-app -n "$namespace" \
  -o jsonpath='{.spec.clusterIP}')
printf '\nDirect health check from a cluster node (without Ingress):\n'
printf 'curl -i http://%s/health\n' "$app_ip"
printf '\nIncrement check (first request for number 42):\n'
printf 'curl -i -H "Content-Type: application/json" -d '\''{"number":42}'\'' http://%s/increment\n' "$app_ip"
