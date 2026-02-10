# -----------------------------------------------------------------------------
# storage.tf - GCS bucket for Terraform remote state
# -----------------------------------------------------------------------------
# Created during Phase 1 (local state). Bootstrap script migrates state here.
# -----------------------------------------------------------------------------

resource "google_storage_bucket" "terraform_state" {
  project  = google_project.this.project_id
  name     = "${var.project_id}-tfstate"
  location = var.region

  force_destroy = false

  versioning {
    enabled = true
  }

  lifecycle_rule {
    condition {
      num_newer_versions = 5
    }
    action {
      type = "Delete"
    }
  }

  uniform_bucket_level_access = true

  labels = local.labels

  depends_on = [google_project_service.apis["storage.googleapis.com"]]
}
