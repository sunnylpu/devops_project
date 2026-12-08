#!/usr/bin/env bash
# ==============================================================================
# Script: run.sh
# Purpose: One-command end-to-end cloud infrastructure provisioning, dynamic
#          inventory synthesis, Ansible configuration management, and Nagios Core
#          monitoring activation (CO3, CO4, CO5, CO6).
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
echo "      DevOps Automated Infrastructure Lifecycle Pipeline          "
echo "=================================================================="
echo "Syllabus Coverage: CO3 (Monitoring), CO4 (IaC), CO5 & CO6 (Ansible)"
echo "------------------------------------------------------------------"

# Step 1: Check tools
for cmd in terraform ansible aws; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "Error: Required tool '$cmd' is not installed or not in PATH."
    exit 1
  fi
done

# Step 2: Validate AWS Credentials
echo "[1/4] Checking AWS Authentication..."
aws sts get-caller-identity --output table

# Step 3: Check Remote Backend
echo "[2/4] Verifying S3 & DynamoDB Remote State Backend..."
if [ ! -f "$ROOT_DIR/terraform/backend.tf" ]; then
  echo "Remote backend not yet configured. Bootstrapping S3 + DynamoDB state storage..."
  "$SCRIPT_DIR/setup-backend.sh"
fi

# Step 4: Initialize & Apply Terraform Infrastructure
echo "[3/4] Initializing Terraform with Remote S3 Backend..."
cd "$ROOT_DIR/terraform"
terraform init -reconfigure

echo "[4/4] Provisioning Infrastructure & Triggering Automated Configuration..."
echo "Running: terraform apply -auto-approve"
terraform apply -auto-approve

echo ""
echo "=================================================================="
echo "              DEPLOYMENT SUCCESSFULLY COMPLETED!                  "
echo "=================================================================="
APP_URL="$(terraform output -raw app_url 2>/dev/null || echo 'N/A')"
GRAFANA_URL="$(terraform output -raw grafana_url 2>/dev/null || echo 'N/A')"
PROM_URL="$(terraform output -raw prometheus_url 2>/dev/null || echo 'N/A')"
NAGIOS_URL="$(terraform output -raw nagios_url 2>/dev/null || echo 'N/A')"
NAGIOS_USER="$(terraform output -raw nagios_admin_user 2>/dev/null || echo 'nagiosadmin')"
SSH_APP="$(terraform output -raw ssh_command_app 2>/dev/null || echo 'N/A')"
SSH_NAGIOS="$(terraform output -raw ssh_command_nagios 2>/dev/null || echo 'N/A')"

echo "Application Web URL:       $APP_URL"
echo "Application Health Probe:  $APP_URL/health"
echo "Grafana Dashboard (3000):  $GRAFANA_URL (Anonymous Viewer Enabled)"
echo "Prometheus Server (9090):  $PROM_URL"
echo "Nagios Core Dashboard:     $NAGIOS_URL"
echo "Nagios Admin User:         $NAGIOS_USER"
echo "Nagios Admin Password:     (Configured in terraform.tfvars or default DevOpsAdmin2026!)"
echo ""
echo "Direct SSH Access (from terraform/ directory):"
echo "  App Server:    $SSH_APP"
echo "  Nagios Server: $SSH_NAGIOS"
echo "=================================================================="
