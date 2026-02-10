# -----------------------------------------------------------------------------
# project.tf - GCP project creation and API enablement
# -----------------------------------------------------------------------------

resource "google_project" "this" {
  name            = var.project_name
  project_id      = var.project_id
  org_id          = var.folder_id == "" ? var.org_id : null
  folder_id       = var.folder_id != "" ? var.folder_id : null
  billing_account = var.billing_account

  labels = local.labels

  deletion_policy = var.project_deletion_policy
}

# -----------------------------------------------------------------------------
# APIs - Enable required Google Cloud APIs
# -----------------------------------------------------------------------------

locals {
  required_apis = [
    "run.googleapis.com",
    "sqladmin.googleapis.com",
    "secretmanager.googleapis.com",
    "compute.googleapis.com",
    "iam.googleapis.com",
    "cloudresourcemanager.googleapis.com",
    "storage.googleapis.com",
    "artifactregistry.googleapis.com",
  ]
}

resource "google_project_service" "apis" {
  for_each = toset(local.required_apis)

  project = google_project.this.project_id
  service = each.value

  disable_dependent_services = false
  disable_on_destroy         = false
}
