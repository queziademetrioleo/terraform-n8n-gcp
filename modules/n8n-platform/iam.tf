# -----------------------------------------------------------------------------
# iam.tf - Service account and IAM bindings (least privilege)
# -----------------------------------------------------------------------------

resource "google_service_account" "cloud_run" {
  project      = google_project.this.project_id
  account_id   = "${var.app_name}-cloud-run-sa"
  display_name = "Cloud Run Service Account for ${var.app_name}"
  description  = "Dedicated service account for the N8N Cloud Run service (${var.environment})"

  depends_on = [google_project_service.apis["iam.googleapis.com"]]
}

# Cloud SQL Client - connect to Cloud SQL via connector
resource "google_project_iam_member" "cloud_run_sql_client" {
  project = google_project.this.project_id
  role    = "roles/cloudsql.client"
  member  = "serviceAccount:${google_service_account.cloud_run.email}"
}

# Secret Manager Accessor - read secrets as env vars
resource "google_project_iam_member" "cloud_run_secret_accessor" {
  project = google_project.this.project_id
  role    = "roles/secretmanager.secretAccessor"
  member  = "serviceAccount:${google_service_account.cloud_run.email}"
}

# Cloud Trace Agent - write traces
resource "google_project_iam_member" "cloud_run_trace_agent" {
  project = google_project.this.project_id
  role    = "roles/cloudtrace.agent"
  member  = "serviceAccount:${google_service_account.cloud_run.email}"
}

# Logging Writer - write application logs
resource "google_project_iam_member" "cloud_run_log_writer" {
  project = google_project.this.project_id
  role    = "roles/logging.logWriter"
  member  = "serviceAccount:${google_service_account.cloud_run.email}"
}

# Metrics Writer - write custom metrics
resource "google_project_iam_member" "cloud_run_metrics_writer" {
  project = google_project.this.project_id
  role    = "roles/monitoring.metricWriter"
  member  = "serviceAccount:${google_service_account.cloud_run.email}"
}
