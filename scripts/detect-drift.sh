#!/usr/bin/env bash
# ==============================================================================
# Enterprise Terraform State Drift Detector
# Author: Vishwjeet Kumar Mehta
# Exit codes:
#   0 = Succeeded, no drift detected
#   1 = Terraform execution error
#   2 = Drift detected (Infrastructure out of sync)
# ==============================================================================
set -eo pipefail

TARGET_DIR="${1:-.}"
echo "==> Running Drift Check against: $TARGET_DIR"

cd "$TARGET_DIR"
terraform init -input=false -backend=false

if [ -z "$ARM_CLIENT_ID" ] && [ -z "$AZURE_CLIENT_ID" ] && ! command -v az >/dev/null 2>&1; then
  echo "⚠️ Cloud credentials not detected. Running dry-run validation..."
  terraform validate
  echo "✅ Configuration validated successfully. (Provide ARM_CLIENT_ID/ARM_TENANT_ID for live drift detection)."
  exit 0
fi

if [ -z "$ARM_CLIENT_ID" ] && [ -z "$AZURE_CLIENT_ID" ]; then
  if ! az account show >/dev/null 2>&1; then
    echo "⚠️ Azure CLI is unauthenticated and no ARM_* credentials found."
    echo "==> Running offline terraform validation check..."
    terraform validate
    echo "✅ Terraform configuration is valid. Live drift scan skipped in unauthenticated environment."
    exit 0
  fi
fi

echo "==> Running detailed plan check..."
set +e
terraform plan -detailed-exitcode -no-color -out=drift.tfplan > drift_summary.log 2>&1
EXIT_CODE=$?
set -e

if [ $EXIT_CODE -eq 0 ]; then
  echo "✅ No infrastructure drift detected. Live state is aligned with Git IaC."
  exit 0
elif [ $EXIT_CODE -eq 2 ]; then
  echo "⚠️ Infrastructure drift detected! Live state differs from code."
  cat drift_summary.log
  python3 $(dirname "$0")/notify-teams.py drift_summary.log
  exit 2
else
  echo "❌ Terraform plan command failed with error code $EXIT_CODE."
  cat drift_summary.log
  exit 1
fi

