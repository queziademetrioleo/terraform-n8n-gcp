# -----------------------------------------------------------------------------
# outputs.tf - Useful outputs after terraform apply
# -----------------------------------------------------------------------------

output "project_id" {
  description = "GCP project ID created for N8N"
  value       = google_project.n8n.project_id
}

output "cloud_run_url" {
  description = "Cloud Run service URL (use this to access N8N)"
  value       = google_cloud_run_v2_service.n8n.uri
}

output "cloud_run_service_name" {
  description = "Cloud Run service name"
  value       = google_cloud_run_v2_service.n8n.name
}

output "cloud_sql_instance_name" {
  description = "Cloud SQL instance name"
  value       = google_sql_database_instance.n8n.name
}

output "cloud_sql_connection_name" {
  description = "Cloud SQL connection name (used by Cloud SQL connector)"
  value       = google_sql_database_instance.n8n.connection_name
}

output "cloud_sql_ip" {
  description = "Cloud SQL instance IP address"
  value       = google_sql_database_instance.n8n.public_ip_address
}

output "service_account_email" {
  description = "Service account email used by Cloud Run"
  value       = google_service_account.cloud_run.email
}

output "db_password_secret_id" {
  description = "Secret Manager secret ID for the database password"
  value       = google_secret_manager_secret.db_password.secret_id
}

output "n8n_encryption_key_secret_id" {
  description = "Secret Manager secret ID for the N8N encryption key"
  value       = google_secret_manager_secret.n8n_encryption_key.secret_id
}

output "terraform_state_bucket" {
  description = "GCS bucket name where Terraform state is stored"
  value       = google_storage_bucket.terraform_state.name
}

output "custom_domain_dns_records" {
  description = "DNS records to configure for the custom domain (if custom_domain is set)"
  value       = var.custom_domain != "" ? google_cloud_run_domain_mapping.custom_domain[0].status[0].resource_records : []
}

output "next_steps" {
  description = "Post-deployment instructions"
  value       = <<-EOT
    ============================================================
    N8N deployment complete!
    ============================================================

    1. Access N8N at: ${google_cloud_run_v2_service.n8n.uri}

    2. On first access, create your admin account.

    3. IMPORTANT: Save these Secret Manager references:
       - DB Password:      ${google_secret_manager_secret.db_password.secret_id}
       - Encryption Key:   ${google_secret_manager_secret.n8n_encryption_key.secret_id}

    ${var.custom_domain != "" ? "4. Configure DNS records for ${var.custom_domain} as shown in custom_domain_dns_records output." : "4. To set up a custom domain, set the custom_domain variable and re-apply."}

    5. For production hardening, consider:
       - Setting up Cloud Armor WAF
       - Enabling Identity-Aware Proxy (IAP)
       - Configuring alerting policies in Cloud Monitoring
    ============================================================
  EOT
}
