# -----------------------------------------------------------------------------
# provider.tf - Google Cloud provider configuration
# -----------------------------------------------------------------------------
# NOTE: We intentionally do NOT set a default "project" here because this
# Terraform config creates the GCP project from scratch. The project does not
# exist at init time. Every resource explicitly sets its own project attribute
# via google_project.n8n.project_id, which creates a proper dependency chain.
# -----------------------------------------------------------------------------

provider "google" {
  region = var.region
  # project is NOT set — it will be created by google_project.n8n
}

provider "google-beta" {
  region = var.region
  # project is NOT set — it will be created by google_project.n8n
}
