# -----------------------------------------------------------------------------
# outputs.tf - Production environment outputs (proxy from module)
# -----------------------------------------------------------------------------

output "project_id" {
  description = "GCP project ID"
  value       = module.n8n.project_id
}

output "n8n_url" {
  description = "URL to access N8N"
  value       = module.n8n.n8n_url
}

output "cloud_run_url" {
  description = "Cloud Run direct URL"
  value       = module.n8n.cloud_run_url
}

output "cloud_run_service_name" {
  value = module.n8n.cloud_run_service_name
}

output "cloud_sql_instance_name" {
  value = module.n8n.cloud_sql_instance_name
}

output "cloud_sql_connection_name" {
  value = module.n8n.cloud_sql_connection_name
}

output "service_account_email" {
  value = module.n8n.service_account_email
}

output "terraform_state_bucket" {
  value = module.n8n.terraform_state_bucket
}

output "artifact_registry_url" {
  value = module.n8n.artifact_registry_url
}

output "n8n_image_used" {
  value = module.n8n.n8n_image_used
}

output "load_balancer_ip" {
  value = module.n8n.load_balancer_ip
}

output "db_password_secret_id" {
  value     = module.n8n.db_password_secret_id
  sensitive = true
}

output "n8n_encryption_key_secret_id" {
  value     = module.n8n.n8n_encryption_key_secret_id
  sensitive = true
}

output "environment" {
  value = module.n8n.environment
}
