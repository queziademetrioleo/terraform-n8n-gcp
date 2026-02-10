# -----------------------------------------------------------------------------
# envs/staging/main.tf - Staging environment
# -----------------------------------------------------------------------------
# Usage:
#   cd envs/staging
#   terraform init
#   terraform plan -var-file="terraform.tfvars"
#   terraform apply -var-file="terraform.tfvars"
# -----------------------------------------------------------------------------

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.0"
    }
    google-beta = {
      source  = "hashicorp/google-beta"
      version = "~> 5.0"
    }
  }
}

provider "google" {
  region = var.region
}

provider "google-beta" {
  region = var.region
}

module "n8n" {
  source = "../../modules/n8n-platform"

  # Organization & Billing
  org_id          = var.org_id
  billing_account = var.billing_account
  folder_id       = var.folder_id

  # Project
  project_id              = var.project_id
  project_name            = var.project_name
  project_deletion_policy = var.project_deletion_policy
  region                  = var.region
  environment             = "staging"

  # Application
  app_name      = var.app_name
  n8n_image     = var.n8n_image
  n8n_image_tag = var.n8n_image_tag

  # Cloud Run - staging: keep 1 instance warm
  cloud_run_min_instances = var.cloud_run_min_instances
  cloud_run_max_instances = var.cloud_run_max_instances
  cloud_run_cpu           = var.cloud_run_cpu
  cloud_run_memory        = var.cloud_run_memory
  cloud_run_cpu_boost     = var.cloud_run_cpu_boost
  cloud_run_ingress       = var.cloud_run_ingress

  # Cloud SQL
  db_tier                        = var.db_tier
  db_name                        = var.db_name
  db_user                        = var.db_user
  db_disk_size                   = var.db_disk_size
  db_disk_autoresize             = var.db_disk_autoresize
  db_availability_type           = var.db_availability_type
  db_backup_enabled              = var.db_backup_enabled
  db_backup_point_in_time_recovery = var.db_backup_point_in_time_recovery
  db_maintenance_window_day      = var.db_maintenance_window_day
  db_maintenance_window_hour     = var.db_maintenance_window_hour
  db_deletion_protection         = var.db_deletion_protection

  # Networking
  custom_domain = var.custom_domain
  enable_waf    = var.enable_waf

  # N8N
  n8n_encryption_key = var.n8n_encryption_key
  n8n_webhook_url    = var.n8n_webhook_url

  # Labels
  labels = var.labels
}
