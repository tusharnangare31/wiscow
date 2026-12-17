# Wisecow on Kubernetes (Accuknox DevOps Trainee Assessment)

Source: https://github.com/nyrahul/wisecow

## Layout
| Path | Purpose |
|---|---|
| `wisecow.sh` | Wisecow HTTP server (RFC HTTP/1.1 headers + graceful SIGTERM shutdown) |
| `Dockerfile` | Ubuntu 22.04 image, non-root (`10001`), port `4499` |
| `k8s/deployment.yaml`, `service.yaml` | 2 replicas, HTTP probes, non-root seccomp, `ClusterIP` service |
| `k8s/certificate.yaml`, `ingress.yaml` | TLS via `cert-manager` + NGINX Ingress (`wisecow-tls`) |
| `.github/workflows/ci-cd.yaml` | Validate/smoke-test, push to GHCR, deploy to Kubernetes |
| `scripts/system_health_monitor.sh` | Problem 2, objective 1: CPU, memory, disk, and process monitor |
| `scripts/app_health_checker.sh` | Problem 2, objective 4: HTTP status uptime checker |

## Fastest path
    ./scripts/deploy-local.sh                        # minikube + cert-manager + TLS, fully automated
    ./scripts/push-to-github.sh tusharnangare31 wiscow

## Run locally
    docker build -t wisecow .
    docker run --rm -p 4499:4499 wisecow
    curl -i http://localhost:4499

## Deploy to Kubernetes (minikube example)
    minikube addons enable ingress
    kubectl apply -f https://github.com/cert-manager/cert-manager/releases/download/v1.15.3/cert-manager.yaml
    kubectl -n cert-manager rollout status deploy/cert-manager-webhook --timeout=180s
    kubectl apply -f k8s/
    echo "$(minikube ip) wisecow.local" | sudo tee -a /etc/hosts
    curl -k https://wisecow.local

TLS is terminated at the Ingress using a cert-manager-issued certificate stored in
the `wisecow-tls` Secret (self-signed here; swap in a Let's Encrypt `ClusterIssuer` for a real domain).

## CI/CD setup
1. Every push/PR to `main` runs the `validate` job (`bash -n`, `shellcheck`, `yamllint`, Docker build + HTTP smoke test, and health script check).
2. On push to `main` (or manual dispatch), `build-and-push` publishes `ghcr.io/<owner>/<repo>:<sha>` and `:latest`.
   Set the GHCR package visibility to public (GitHub > Packages > package settings) so the cluster can pull it without an `imagePullSecret`.
3. Add repository secret `KUBE_CONFIG` (Settings > Secrets and variables > Actions) for the `deploy` job:
   - Linux: `base64 -w0 ~/.kube/config`
   - macOS: `base64 -i ~/.kube/config | tr -d '\n'`
4. If the cluster is local (minikube/kind), change the `deploy` job to `runs-on: self-hosted`.

## Scripts
    ./scripts/system_health_monitor.sh                                 # one-off check, exit 1 on alert
    CPU_THRESHOLD=70 ./scripts/system_health_monitor.sh -i 30          # loop every 30s
    ./scripts/app_health_checker.sh -k https://wisecow.local http://localhost:4499
