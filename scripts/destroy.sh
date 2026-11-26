#!/usr/bin/env bash
# ==============================================================================
# Script: destroy.sh
# Purpose: Safe teardown of all provisioned cloud infrastructure (CO4).
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

# Ensure valid CA bundle for macOS
if [ -f "/etc/ssl/cert.pem" ]; then
  export SSL_CERT_FILE="/etc/ssl/cert.pem"
elif python3 -m certifi >/dev/null 2>&1; then
  export SSL_CERT_FILE="$(python3 -m certifi)"
fi

echo "=================================================================="
echo "          DEVOPS INFRASTRUCTURE DESTRUCTION UTILITY               "
echo "=================================================================="
echo "This will destroy all EC2 instances, VPC, security groups, and keys."
read -p "Are you sure you want to proceed with infrastructure destruction? (y/N): " -r CONFIRM
if [[ ! "$CONFIRM" =~ ^[Yy]$ ]]; then
  echo "Destruction aborted by user."
  exit 0
fi

cd "$ROOT_DIR/terraform"
echo "Running: terraform destroy -auto-approve"
terraform destroy -auto-approve

# Clean up local generated sensitive files
rm -f "$ROOT_DIR/terraform/devops_key.pem"
rm -f "$ROOT_DIR/ansible/inventory/hosts.ini"
echo "Cleaned up local SSH keys and dynamic inventory."

echo ""
echo "Infrastructure destroyed."
echo ""
read -p "Do you also want to destroy the S3 remote state bucket & DynamoDB lock table? (y/N): " -r DESTROY_BACKEND
if [[ "$DESTROY_BACKEND" =~ ^[Yy]$ ]]; then
  echo "Destroying remote state backend..."
  cd "$ROOT_DIR/bootstrap"
  terraform destroy -auto-approve
  rm -f "$ROOT_DIR/terraform/backend.tf"
  echo "Remote backend removed."
fi

echo "=================================================================="
echo "                     Teardown Complete!                           "
echo "=================================================================="
