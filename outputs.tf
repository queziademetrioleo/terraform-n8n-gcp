# -----------------------------------------------------------------------------
# outputs.tf - Useful outputs after terraform apply
# -----------------------------------------------------------------------------

output "project_id" {
  description = "GCP project ID created for N8N"
  value       = google_project.n8n.project_id
}

output "n8n_url" {
  description = "URL to access N8N (LB URL if WAF enabled, Cloud Run URL otherwise)"
  value       = var.enable_waf && var.custom_domain != "" ? "https://${var.custom_domain}" : google_cloud_run_v2_service.n8n.uri
}

output "cloud_run_url" {
  description = "Cloud Run service URL (direct access; returns 403 when WAF is enabled)"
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

output "artifact_registry_url" {
  description = "Artifact Registry URL for cached Docker Hub images"
  value       = "${var.region}-docker.pkg.dev/${google_project.n8n.project_id}/${google_artifact_registry_repository.docker_hub.repository_id}"
}

output "n8n_image_used" {
  description = "The full Docker image path used by Cloud Run"
  value       = local.n8n_image
}

# ---------- Load Balancer outputs (only when WAF is enabled) ----------

output "load_balancer_ip" {
  description = "Global Load Balancer IP address (point your DNS A record here)"
  value       = var.enable_waf ? google_compute_global_address.n8n[0].address : null
}

output "waf_policy_name" {
  description = "Cloud Armor WAF policy name (check logs in Cloud Logging)"
  value       = var.enable_waf ? google_compute_security_policy.n8n[0].name : null
}

output "custom_domain_dns_records" {
  description = "DNS records to configure for the custom domain"
  value       = var.enable_waf && var.custom_domain != "" ? "Create an A record: ${var.custom_domain} → ${google_compute_global_address.n8n[0].address}" : (var.custom_domain != "" && !var.enable_waf ? "See google_cloud_run_domain_mapping status for CNAME records" : "No custom domain configured")
}

output "next_steps" {
  description = "Post-deployment instructions"
  value       = <<-EOT
    ============================================================
    N8N deployment complete!
    ============================================================

    1. Access N8N at: ${var.enable_waf && var.custom_domain != "" ? "https://${var.custom_domain}" : google_cloud_run_v2_service.n8n.uri}
       ${var.enable_waf ? "(Cloud Run direct URL is blocked — traffic goes through the Load Balancer)" : ""}

    2. On first access, create your admin account.

    3. IMPORTANT: Save these Secret Manager references:
       - DB Password:      ${google_secret_manager_secret.db_password.secret_id}
       - Encryption Key:   ${google_secret_manager_secret.n8n_encryption_key.secret_id}

    ${var.enable_waf && var.custom_domain != "" ? "4. Point DNS A record: ${var.custom_domain} → ${google_compute_global_address.n8n[0].address}\n       SSL certificate will auto-provision after DNS propagation (up to 60 min).\n       Check status: gcloud compute ssl-certificates list --project ${var.project_id}" : var.custom_domain != "" ? "4. Configure DNS records for ${var.custom_domain} as shown in custom_domain_dns_records output." : "4. To set up a custom domain, set custom_domain and enable_waf variables."}

    ${var.enable_waf ? "5. Cloud Armor WAF rules are in PREVIEW mode (log-only).\n       Monitor logs, then set preview = false in loadbalancer.tf to enforce.\n       Logs: resource.type=\"network_security_policy\" in Cloud Logging" : "5. For production hardening, set enable_waf = true with a custom_domain."}
    ============================================================
  EOT
}
