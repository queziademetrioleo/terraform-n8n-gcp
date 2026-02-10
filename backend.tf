# -----------------------------------------------------------------------------
# backend.tf - Terraform state backend configuration
# -----------------------------------------------------------------------------
#
# BOOTSTRAP FLOW (from absolute zero):
#
#   Phase 1 - Local state (project doesn't exist yet):
#     This file starts with a local backend. Terraform creates the GCP project,
#     all resources, AND the GCS bucket for state — all using local state.
#
#   Phase 2 - Migrate to GCS (after first apply):
#     The bootstrap.sh script automatically uncomments the GCS backend below
#     and runs "terraform init -migrate-state" to move the state into the
#     bucket that was just created.
#
# If you prefer to run manually, see the instructions in README.md.
# -----------------------------------------------------------------------------

# Phase 1: Local backend (used during initial bootstrap)
terraform {
  backend "local" {
    path = "terraform.tfstate"
  }
}

# Phase 2: Uncomment this block and remove the local backend above after
# the first "terraform apply" completes. Then run:
#   terraform init -migrate-state
#
# terraform {
#   backend "gcs" {
#     bucket = "<PROJECT_ID>-tfstate"   # Replace with: var.project_id + "-tfstate"
#     prefix = "terraform/state"
#   }
# }
