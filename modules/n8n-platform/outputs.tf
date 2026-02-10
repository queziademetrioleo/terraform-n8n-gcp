# -----------------------------------------------------------------------------
# outputs.tf - Module outputs
# -----------------------------------------------------------------------------

output "project_id" {
  description = "GCP project ID"
  value       = google_project.this.project_id
}

output "n8n_url" {
  description = "URL to access N8N"
  value       = var.enable_waf && var.custom_domain != "" ? "https://${var.custom_domain}" : google_cloud_run_v2_service.this.uri
}

output "cloud_run_url" {
  description = "Cloud Run direct URL (403 when WAF enabled)"
  value       = google_cloud_run_v2_service.this.uri
}

output "cloud_run_service_name" {
  value = google_cloud_run_v2_service.this.name
}

output "cloud_sql_instance_name" {
  value = google_sql_database_instance.this.name
}

output "cloud_sql_connection_name" {
  value = google_sql_database_instance.this.connection_name
}

output "service_account_email" {
  value = google_service_account.cloud_run.email
}

output "db_password_secret_id" {
  value = google_secret_manager_secret.db_password.secret_id
}

output "n8n_encryption_key_secret_id" {
  value = google_secret_manager_secret.n8n_encryption_key.secret_id
}

output "terraform_state_bucket" {
  value = google_storage_bucket.terraform_state.name
}

output "artifact_registry_url" {
  value = "${var.region}-docker.pkg.dev/${google_project.this.project_id}/${google_artifact_registry_repository.docker_hub.repository_id}"
}

output "n8n_image_used" {
  value = local.n8n_image
}

output "load_balancer_ip" {
  value = var.enable_waf ? google_compute_global_address.this[0].address : null
}

output "environment" {
  value = var.environment
}
