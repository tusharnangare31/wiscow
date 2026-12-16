# Wisecow on Kubernetes (Accuknox DevOps Trainee Assessment)

Source: https://github.com/nyrahul/wisecow

## Layout
| Path | Purpose |
|---|---|
| `wisecow.sh` | Original application |
| `Dockerfile` | Ubuntu 22.04 image, non-root, port 4499 |
| `k8s/deployment.yaml`, `service.yaml` | 2 replicas + ClusterIP service |
| `k8s/certificate.yaml`, `ingress.yaml` | TLS via cert-manager + NGINX Ingress |
| `.github/workflows/ci-cd.yaml` | Build, push to GHCR, deploy to cluster |
| `scripts/system_health_monitor.sh` | Problem 2, objective 1 |
| `scripts/app_health_checker.sh` | Problem 2, objective 4 |

## Fastest path
    ./scripts/deploy-local.sh                       # minikube + cert-manager + TLS, fully automated
    ./scripts/push-to-github.sh <username> wisecow  # fills in your username and pushes

## Run locally
    docker build -t wisecow .
    docker run -p 4499:4499 wisecow
    curl localhost:4499

## Deploy to Kubernetes (minikube example)
    minikube addons enable ingress
    kubectl apply -f https://github.com/cert-manager/cert-manager/releases/latest/download/cert-manager.yaml
    # edit the image in k8s/deployment.yaml, then:
    kubectl apply -f k8s/
    echo "$(minikube ip) wisecow.local" | sudo tee -a /etc/hosts
    curl -k https://wisecow.local

TLS is terminated at the Ingress using a cert-manager-issued certificate stored in
the `wisecow-tls` Secret (self-signed here; swap in a Let's Encrypt issuer for a real domain).

## CI/CD setup
1. Push to `main`: the workflow builds and pushes `ghcr.io/<owner>/wisecow:<sha>` and `:latest`.
   Set the package visibility to public (GitHub > Packages > wisecow > settings) so the cluster can pull it.
2. Add repo secret `KUBE_CONFIG` = `base64 -w0 ~/.kube/config`.
3. If the cluster is local (minikube/kind), change the deploy job to `runs-on: self-hosted`.

## Scripts
    ./scripts/system_health_monitor.sh                          # one-off check, exit 1 on alert
    CPU_THRESHOLD=70 ./scripts/system_health_monitor.sh -i 30   # loop every 30s
    ./scripts/app_health_checker.sh -k https://wisecow.local http://localhost:4499
