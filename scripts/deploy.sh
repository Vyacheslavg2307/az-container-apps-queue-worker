#!/usr/bin/env bash
set -euo pipefail

# First deployment: registry, then images, then everything else.
# Terraform asks for confirmation before each apply.
# The custom domain and its certificate are separate steps (see README).
# Usage: ./scripts/deploy.sh

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TERRAFORM_DIR="$(dirname "$SCRIPT_DIR")/terraform"

for tool in az terraform docker curl; do
  command -v "$tool" > /dev/null || { echo "ERROR: $tool not found" >&2; exit 1; }
done

for file in terraform.tfvars backend.hcl; do
  if [ ! -f "$TERRAFORM_DIR/$file" ]; then
    echo "ERROR: terraform/$file is missing. Copy $file.example and fill it in." >&2
    exit 1
  fi
done

az account show > /dev/null 2>&1 || { echo "ERROR: run 'az login' first" >&2; exit 1; }
ARM_SUBSCRIPTION_ID="${ARM_SUBSCRIPTION_ID:-$(az account show --query id -o tsv)}"
export ARM_SUBSCRIPTION_ID
echo "Subscription: $(az account show --subscription "$ARM_SUBSCRIPTION_ID" --query name -o tsv)"

tf() { terraform -chdir="$TERRAFORM_DIR" "$@"; }

echo "=== 1/4 Container registry ==="
tf init -backend-config=backend.hcl
tf apply -target=azurerm_container_registry.acr

echo "=== 2/4 Images ==="
"$SCRIPT_DIR/build-and-push.sh"

echo "=== 3/4 Platform ==="
tf apply

echo "=== 4/4 Health check ==="
API_URL="$(tf output -raw api_url)"
curl -sS --fail --retry 12 --retry-delay 5 --retry-all-errors "$API_URL/health"
echo
echo "API: $API_URL"
echo "Worker logs: az containerapp logs show -n $(tf output -raw worker_app_name) -g $(tf output -raw resource_group_name) --follow"
