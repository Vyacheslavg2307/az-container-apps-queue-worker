#!/usr/bin/env bash
set -euo pipefail

# Build both images for linux/amd64 and push them to Azure Container Registry.
# Usage: ./scripts/build-and-push.sh [tag]    (default tag: latest)

TAG="${1:-latest}"
PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TERRAFORM_DIR="$PROJECT_DIR/terraform"

ACR_NAME="$(terraform -chdir="$TERRAFORM_DIR" output -raw acr_name)"
ACR_LOGIN_SERVER="$(terraform -chdir="$TERRAFORM_DIR" output -raw acr_login_server)"

echo "Logging in to $ACR_LOGIN_SERVER"
az acr login --name "$ACR_NAME"

for app in api worker; do
  image="$ACR_LOGIN_SERVER/$app:$TAG"
  echo "Building $image"
  # Container Apps only runs linux/amd64 images.
  docker build --platform linux/amd64 -t "$image" "$PROJECT_DIR/apps/$app"
  docker push "$image"
done
