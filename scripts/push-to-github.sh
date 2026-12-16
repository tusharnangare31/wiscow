#!/usr/bin/env bash
# Usage: ./scripts/push-to-github.sh <github-username> [repo-name]
# Fills in your username, commits, and pushes to a (new, empty) public GitHub repo.
set -euo pipefail
cd "$(dirname "$0")/.."
USER_NAME=${1:?usage: $0 <github-username> [repo-name]}
REPO=${2:-wisecow}
LOWER=$(echo "$USER_NAME" | tr '[:upper:]' '[:lower:]')
sed -i "s|YOUR_GITHUB_USERNAME|${LOWER}|" k8s/deployment.yaml
rm -rf .git
git init -b main
git add .
git commit -m "Wisecow: Docker, Kubernetes, TLS, CI/CD, scripts"
git remote add origin "https://github.com/${USER_NAME}/${REPO}.git"
echo "Create an EMPTY public repo '${REPO}' on GitHub first, then press Enter to push."
read -r _
git push -u origin main
echo "Now add the KUBE_CONFIG secret: Settings > Secrets and variables > Actions"
echo "  value: base64 -w0 ~/.kube/config"
