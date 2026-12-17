#!/usr/bin/env bash
# Usage: ./scripts/push-to-github.sh <github-username> [repo-name]
# Updates image/repo references without wiping git history, and pushes main.
set -euo pipefail
cd "$(dirname "$0")/.."

USER_NAME=${1:?usage: $0 <github-username> [repo-name]}
REPO=${2:-wiscow}
USER_LOWER=$(printf '%s' "$USER_NAME" | tr '[:upper:]' '[:lower:]')
REPO_LOWER=$(printf '%s' "$REPO" | tr '[:upper:]' '[:lower:]')
REMOTE_URL="https://github.com/${USER_NAME}/${REPO}.git"
IMAGE="ghcr.io/${USER_LOWER}/${REPO_LOWER}:latest"

# Portable in-place edit (works on both macOS BSD sed and GNU sed)
sed -E "s|^([[:space:]]*image:[[:space:]]*).*|\1${IMAGE}|" \
  k8s/deployment.yaml > k8s/deployment.yaml.tmp
mv k8s/deployment.yaml.tmp k8s/deployment.yaml

if [ ! -d .git ]; then
  git init -b main
else
  git branch -M main
fi

git add -A
if ! git diff --cached --quiet; then
  git commit -m "chore: configure GitHub repository and GHCR image (${IMAGE})"
fi

if git remote get-url origin >/dev/null 2>&1; then
  git remote set-url origin "$REMOTE_URL"
else
  git remote add origin "$REMOTE_URL"
fi

echo "Ensure public repo '${USER_NAME}/${REPO}' exists on GitHub, then press Enter to push."
read -r _
git push -u origin main

echo "Now add the KUBE_CONFIG secret: Settings > Secrets and variables > Actions"
echo "  Linux: base64 -w0 ~/.kube/config"
echo "  macOS: base64 -i ~/.kube/config | tr -d '\n'"
