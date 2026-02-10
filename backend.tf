# -----------------------------------------------------------------------------
# backend.tf - Remote state storage in Google Cloud Storage
# -----------------------------------------------------------------------------
# The GCS bucket must be created before running terraform init.
# Use the bootstrap script or create it manually:
#
#   gsutil mb -p <PROJECT_ID> -l <REGION> gs://<BUCKET_NAME>
#   gsutil versioning set on gs://<BUCKET_NAME>
#
# Then update the bucket name below before running terraform init.
# -----------------------------------------------------------------------------

terraform {
  backend "gcs" {
    bucket = "n8n-terraform-state-bucket"
    prefix = "terraform/state"
  }
}
