#!/usr/bin/env bash
# =============================================================================
# bootstrap.sh - Deploy N8N on GCP from absolute zero
# =============================================================================
#
# This script automates the full deployment:
#   Phase 1: terraform init (local state) → terraform apply (creates everything)
#   Phase 2: Migrate state to the GCS bucket that was just created
#
# Prerequisites:
#   - gcloud CLI installed and authenticated (gcloud auth application-default login)
#   - terraform >= 1.5.0 installed
#   - envs/<env>/terraform.tfvars configured with your values
#
# Usage:
#   chmod +x bootstrap.sh
#   ./bootstrap.sh <environment>
#
# Examples:
#   ./bootstrap.sh dev
#   ./bootstrap.sh staging
#   ./bootstrap.sh prod
#
# =============================================================================

set -euo pipefail

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

log_info()  { echo -e "${BLUE}[INFO]${NC}  $*"; }
log_ok()    { echo -e "${GREEN}[OK]${NC}    $*"; }
log_warn()  { echo -e "${YELLOW}[WARN]${NC}  $*"; }
log_error() { echo -e "${RED}[ERROR]${NC} $*"; }

# ---------------------------------------------------------------------------
# Parse arguments
# ---------------------------------------------------------------------------

if [ $# -lt 1 ]; then
    log_error "Usage: $0 <environment>"
    log_error "  Environments: dev, staging, prod"
    log_error ""
    log_error "Examples:"
    log_error "  $0 dev"
    log_error "  $0 prod"
    exit 1
fi

ENV="$1"

if [[ ! "$ENV" =~ ^(dev|staging|prod)$ ]]; then
    log_error "Invalid environment: ${ENV}"
    log_error "  Must be one of: dev, staging, prod"
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV_DIR="${SCRIPT_DIR}/envs/${ENV}"

if [ ! -d "$ENV_DIR" ]; then
    log_error "Environment directory not found: ${ENV_DIR}"
    exit 1
fi

echo ""
echo "============================================================"
echo "  N8N Bootstrap - Environment: ${ENV}"
echo "============================================================"
echo ""

# ---------------------------------------------------------------------------
# Pre-flight checks
# ---------------------------------------------------------------------------

log_info "Running pre-flight checks..."

if ! command -v terraform &> /dev/null; then
    log_error "terraform is not installed. Install it from: https://developer.hashicorp.com/terraform/downloads"
    exit 1
fi

if ! command -v gcloud &> /dev/null; then
    log_error "gcloud CLI is not installed. Install it from: https://cloud.google.com/sdk/docs/install"
    exit 1
fi

TFVARS_FILE="${ENV_DIR}/terraform.tfvars"
if [ ! -f "$TFVARS_FILE" ]; then
    log_error "terraform.tfvars not found at: ${TFVARS_FILE}"
    log_error "Copy the example and fill in your values:"
    log_error "  cp ${ENV_DIR}/terraform.tfvars.example ${TFVARS_FILE}"
    exit 1
fi

# Extract project_id from tfvars (needed for Phase 2)
PROJECT_ID=$(grep -E '^\s*project_id\s*=' "$TFVARS_FILE" | sed 's/.*=\s*"\(.*\)".*/\1/')
if [ -z "$PROJECT_ID" ]; then
    log_error "Could not extract project_id from ${TFVARS_FILE}"
    exit 1
fi

# Extract app_name from tfvars (defaults to "n8n" if not set)
APP_NAME=$(grep -E '^\s*app_name\s*=' "$TFVARS_FILE" | sed 's/.*=\s*"\(.*\)".*/\1/')
APP_NAME="${APP_NAME:-n8n}"

STATE_BUCKET="${PROJECT_ID}-tfstate"
STATE_PREFIX="env/${ENV}"

log_info "Environment:  ${ENV}"
log_info "Project ID:   ${PROJECT_ID}"
log_info "App name:     ${APP_NAME}"
log_info "State bucket: ${STATE_BUCKET}"
log_info "State prefix: ${STATE_PREFIX}"

# Check gcloud authentication
if ! gcloud auth application-default print-access-token &> /dev/null; then
    log_error "Not authenticated. Run: gcloud auth application-default login"
    exit 1
fi

log_ok "Pre-flight checks passed."

# ---------------------------------------------------------------------------
# Phase 1: Create everything with local state
# ---------------------------------------------------------------------------

echo ""
echo "============================================================"
echo "  PHASE 1: Create infrastructure (${ENV} - local state)"
echo "============================================================"
echo ""

cd "$ENV_DIR"

# Ensure backend.tf uses local backend
BACKEND_FILE="${ENV_DIR}/backend.tf"
if grep -q 'backend "gcs"' "$BACKEND_FILE" && ! grep -q '# *backend "gcs"' "$BACKEND_FILE"; then
    log_error "backend.tf already has an active GCS backend."
    log_error "If this is a fresh deploy, restore the local backend first."
    exit 1
fi

log_info "Initializing Terraform with local backend..."
terraform init

log_info "Validating configuration..."
terraform validate

log_info "Planning infrastructure..."
terraform plan -var-file="terraform.tfvars" -out=tfplan

echo ""
log_warn "Review the plan above. Continue with apply?"
read -p "Type 'yes' to proceed: " CONFIRM
if [ "$CONFIRM" != "yes" ]; then
    log_info "Aborted by user."
    rm -f tfplan
    exit 0
fi

log_info "Applying infrastructure (this may take 10-15 minutes)..."
terraform apply tfplan
rm -f tfplan

log_ok "Phase 1 complete! All infrastructure created."

# ---------------------------------------------------------------------------
# Phase 2: Migrate state to GCS
# ---------------------------------------------------------------------------

echo ""
echo "============================================================"
echo "  PHASE 2: Migrate state to GCS bucket (${ENV})"
echo "============================================================"
echo ""

log_info "Updating backend.tf to use GCS bucket: ${STATE_BUCKET}"

# Replace the backend configuration
cat > "$BACKEND_FILE" << BACKEND_EOF
# -----------------------------------------------------------------------------
# backend.tf - Terraform state backend (GCS - migrated by bootstrap.sh)
# -----------------------------------------------------------------------------

terraform {
  backend "gcs" {
    bucket = "${STATE_BUCKET}"
    prefix = "${STATE_PREFIX}"
  }
}
BACKEND_EOF

log_info "Migrating state to GCS (auto-approve)..."
terraform init -migrate-state -force-copy

log_ok "State successfully migrated to gs://${STATE_BUCKET}/${STATE_PREFIX}/"

# Clean up local state files
if [ -f "terraform.tfstate" ]; then
    log_info "Removing local state file (now stored in GCS)..."
    rm -f terraform.tfstate terraform.tfstate.backup
fi

# ---------------------------------------------------------------------------
# Done
# ---------------------------------------------------------------------------

echo ""
echo "============================================================"
log_ok "DEPLOYMENT COMPLETE! (${ENV})"
echo "============================================================"
echo ""

# Show the N8N URL
N8N_URL=$(terraform output -raw n8n_url 2>/dev/null || echo "")
if [ -n "$N8N_URL" ]; then
    log_info "N8N URL: ${N8N_URL}"
fi

echo ""
log_info "Next steps:"
echo "  1. Access the URL above and create your admin account"
echo "  2. Commit the updated backend.tf to version control"
echo "  3. For future changes:"
echo "     cd envs/${ENV}"
echo "     terraform plan -var-file=terraform.tfvars"
echo "     terraform apply -var-file=terraform.tfvars"
echo ""
log_warn "IMPORTANT: Save the encryption key from Secret Manager."
log_warn "  View it with: gcloud secrets versions access latest --secret=${APP_NAME}-encryption-key --project=${PROJECT_ID}"
echo ""
