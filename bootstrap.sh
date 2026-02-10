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
#   - terraform.tfvars configured with your values
#
# Usage:
#   chmod +x bootstrap.sh
#   ./bootstrap.sh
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

if [ ! -f "terraform.tfvars" ]; then
    log_error "terraform.tfvars not found. Copy the example and fill in your values:"
    log_error "  cp terraform.tfvars.example terraform.tfvars"
    exit 1
fi

# Extract project_id from tfvars (needed for Phase 2)
PROJECT_ID=$(grep -E '^\s*project_id\s*=' terraform.tfvars | sed 's/.*=\s*"\(.*\)".*/\1/')
if [ -z "$PROJECT_ID" ]; then
    log_error "Could not extract project_id from terraform.tfvars"
    exit 1
fi

# Extract app_name from tfvars (defaults to "n8n" if not set)
APP_NAME=$(grep -E '^\s*app_name\s*=' terraform.tfvars | sed 's/.*=\s*"\(.*\)".*/\1/')
APP_NAME="${APP_NAME:-n8n}"

STATE_BUCKET="${PROJECT_ID}-tfstate"
log_info "Project ID: ${PROJECT_ID}"
log_info "App name:   ${APP_NAME}"
log_info "State bucket: ${STATE_BUCKET}"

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
echo "  PHASE 1: Create infrastructure (local state)"
echo "============================================================"
echo ""

# Ensure backend.tf uses local backend
if grep -q 'backend "gcs"' backend.tf && ! grep -q '# *backend "gcs"' backend.tf; then
    log_error "backend.tf already has an active GCS backend."
    log_error "If this is a fresh deploy, restore the local backend first."
    exit 1
fi

log_info "Initializing Terraform with local backend..."
terraform init

log_info "Validating configuration..."
terraform validate

log_info "Planning infrastructure..."
terraform plan -out=tfplan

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
echo "  PHASE 2: Migrate state to GCS bucket"
echo "============================================================"
echo ""

log_info "Updating backend.tf to use GCS bucket: ${STATE_BUCKET}"

# Replace the backend configuration in backend.tf
cat > backend.tf << BACKEND_EOF
# -----------------------------------------------------------------------------
# backend.tf - Terraform state backend configuration (GCS - production)
# -----------------------------------------------------------------------------
# State was migrated from local to GCS by bootstrap.sh
# Bucket: ${STATE_BUCKET}
# -----------------------------------------------------------------------------

terraform {
  backend "gcs" {
    bucket = "${STATE_BUCKET}"
    prefix = "terraform/state"
  }
}
BACKEND_EOF

log_info "Migrating state to GCS (auto-approve)..."
terraform init -migrate-state -force-copy

log_ok "State successfully migrated to gs://${STATE_BUCKET}/terraform/state/"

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
log_ok "DEPLOYMENT COMPLETE!"
echo "============================================================"
echo ""

# Show the Cloud Run URL
CLOUD_RUN_URL=$(terraform output -raw cloud_run_url 2>/dev/null || echo "")
if [ -n "$CLOUD_RUN_URL" ]; then
    log_info "N8N URL: ${CLOUD_RUN_URL}"
fi

echo ""
log_info "Next steps:"
echo "  1. Access the URL above and create your admin account"
echo "  2. Commit the updated backend.tf to version control"
echo "  3. For future changes, just run: terraform plan && terraform apply"
echo ""
log_warn "IMPORTANT: Save the encryption key from Secret Manager."
log_warn "  View it with: gcloud secrets versions access latest --secret=${APP_NAME}-encryption-key --project=${PROJECT_ID}"
echo ""
