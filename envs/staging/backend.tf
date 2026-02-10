# -----------------------------------------------------------------------------
# backend.tf - State backend for staging environment
# -----------------------------------------------------------------------------
# Phase 1: Use local backend (first deploy, before GCS bucket exists)
# Phase 2: Uncomment the "gcs" block below and run:
#   terraform init -migrate-state
# -----------------------------------------------------------------------------

terraform {
  backend "local" {
    path = "terraform.tfstate"
  }

  # -- Phase 2: Uncomment after first deploy --
  # backend "gcs" {
  #   bucket = "<your-project-id>-tfstate"
  #   prefix = "env/staging"
  # }
}
