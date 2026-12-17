#!/usr/bin/env bash
# One-shot local deploy of Wisecow with TLS on minikube.
# Prereqs: docker, minikube, kubectl.  Usage: ./scripts/deploy-local.sh
set -euo pipefail
cd "$(dirname "$0")/.."

for c in docker minikube kubectl; do
  command -v "$c" >/dev/null || { echo "Missing prerequisite: $c"; exit 1; }
done

echo "==> Starting minikube"
minikube status >/dev/null 2>&1 || minikube start --driver=docker
minikube addons enable ingress

echo "==> Installing cert-manager"
kubectl apply -f https://github.com/cert-manager/cert-manager/releases/download/v1.15.3/cert-manager.yaml
kubectl -n cert-manager rollout status deploy/cert-manager-webhook --timeout=180s

echo "==> Building image inside minikube"
eval "$(minikube docker-env)"
docker build -t wisecow:local .

echo "==> Waiting for ingress controller"
for ((i = 1; i <= 30; i++)); do
  kubectl -n ingress-nginx get deploy ingress-nginx-controller >/dev/null 2>&1 && break
  sleep 5
done
kubectl -n ingress-nginx rollout status deploy/ingress-nginx-controller --timeout=180s

echo "==> Deploying manifests (local image)"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
cp k8s/*.yaml "$TMP"/
sed -e 's|image: .*|image: wisecow:local|' -e 's|imagePullPolicy: Always|imagePullPolicy: Never|' \
  "$TMP/deployment.yaml" > "$TMP/deployment.yaml.tmp"
mv "$TMP/deployment.yaml.tmp" "$TMP/deployment.yaml"
kubectl apply -f "$TMP"
kubectl rollout status deploy/wisecow --timeout=120s
kubectl wait --for=condition=Ready certificate/wisecow-tls --timeout=120s

echo
kubectl get pods,svc,ingress,certificate
echo
echo "Done. Add this line to /etc/hosts (Linux):"
echo "  $(minikube ip) wisecow.local"
echo "Then run:  curl -k https://wisecow.local"
echo "(macOS/Windows docker driver: run 'minikube tunnel', map wisecow.local to 127.0.0.1)"
echo "Quick test without ingress:  kubectl port-forward svc/wisecow 8080:80  ->  curl localhost:8080"
