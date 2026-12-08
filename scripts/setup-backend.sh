#!/usr/bin/env bash
# ==============================================================================
# Script: setup-backend.sh
# Purpose: Phase 0 - Provisions AWS S3 Bucket & DynamoDB Table for Terraform
#          Remote State Management and generates terraform/backend.tf (CO4)
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

echo "=================================================================="
echo " [Phase 0] Bootstrapping Terraform Remote State Backend (S3 + DDB)"
echo "=================================================================="

# Ensure valid CA bundle for macOS
if [ -f "/etc/ssl/cert.pem" ]; then
  export SSL_CERT_FILE="/etc/ssl/cert.pem"
elif python3 -m certifi >/dev/null 2>&1; then
  export SSL_CERT_FILE="$(python3 -m certifi)"
fi

# Check AWS credentials
if ! aws sts get-caller-identity >/dev/null 2>&1; then
  echo "Error: Active AWS credentials not found. Run 'aws configure' first."
  exit 1
fi

echo "Active AWS Identity:"
aws sts get-caller-identity --output table

cd "$ROOT_DIR/bootstrap"

echo "Initializing bootstrap module..."
terraform init

echo "Applying bootstrap module to create S3 bucket and DynamoDB lock table..."
terraform apply -auto-approve

echo ""
echo "=================================================================="
echo " S3 & DynamoDB Remote State Backend Created Successfully!"
echo " Generated: terraform/backend.tf"
echo " You can now execute: ./scripts/run.sh"
echo "=================================================================="
