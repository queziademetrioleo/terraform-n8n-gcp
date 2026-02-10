# -----------------------------------------------------------------------------
# variables.tf - Staging environment variables (pass-through to module)
# -----------------------------------------------------------------------------

# ---------- Organization & Billing ----------

variable "org_id" {
  description = "GCP Organization ID"
  type        = string
}

variable "billing_account" {
  description = "GCP Billing Account ID (format: XXXXXX-XXXXXX-XXXXXX)"
  type        = string
}

variable "folder_id" {
  description = "Optional GCP Folder ID. Leave empty for organization root."
  type        = string
  default     = ""
}

# ---------- Project ----------

variable "project_id" {
  description = "GCP project ID to create (6-30 chars, lowercase, globally unique)"
  type        = string
}

variable "project_name" {
  description = "Human-readable display name for the GCP project"
  type        = string
  default     = "N8N Staging"
}

variable "region" {
  description = "GCP region for all resources"
  type        = string
  default     = "southamerica-east1"
}

variable "project_deletion_policy" {
  description = "Project deletion policy: DELETE allows terraform destroy, PREVENT blocks it"
  type        = string
  default     = "PREVENT"
}

# ---------- Application ----------

variable "app_name" {
  description = "Application name used as prefix for resource naming"
  type        = string
  default     = "n8n"
}

variable "n8n_image" {
  description = "Full Docker image path override. Leave empty to use Artifact Registry mirror."
  type        = string
  default     = ""
}

variable "n8n_image_tag" {
  description = "N8N image tag. Pin to specific version for staging."
  type        = string
  default     = "latest"
}

# ---------- Cloud Run ----------

variable "cloud_run_min_instances" {
  description = "Minimum number of Cloud Run instances (1 = always warm)"
  type        = number
  default     = 1
}

variable "cloud_run_max_instances" {
  description = "Maximum number of Cloud Run instances"
  type        = number
  default     = 3
}

variable "cloud_run_cpu" {
  description = "CPU per instance"
  type        = string
  default     = "1"
}

variable "cloud_run_memory" {
  description = "Memory per instance"
  type        = string
  default     = "1Gi"
}

variable "cloud_run_cpu_boost" {
  description = "Enable CPU boost during startup"
  type        = bool
  default     = true
}

variable "cloud_run_ingress" {
  description = "Ingress setting"
  type        = string
  default     = "INGRESS_TRAFFIC_ALL"
}

# ---------- Cloud SQL ----------

variable "db_tier" {
  description = "Cloud SQL machine tier"
  type        = string
  default     = "db-f1-micro"
}

variable "db_name" {
  description = "PostgreSQL database name"
  type        = string
  default     = "n8n"
}

variable "db_user" {
  description = "PostgreSQL user name"
  type        = string
  default     = "n8n"
}

variable "db_disk_size" {
  description = "Disk size in GB"
  type        = number
  default     = 20
}

variable "db_disk_autoresize" {
  description = "Enable automatic disk resize"
  type        = bool
  default     = true
}

variable "db_availability_type" {
  description = "ZONAL or REGIONAL"
  type        = string
  default     = "ZONAL"
}

variable "db_backup_enabled" {
  description = "Enable automated backups"
  type        = bool
  default     = true
}

variable "db_backup_point_in_time_recovery" {
  description = "Enable point-in-time recovery"
  type        = bool
  default     = false
}

variable "db_maintenance_window_day" {
  description = "Maintenance window day (1=Mon, 7=Sun)"
  type        = number
  default     = 7
}

variable "db_maintenance_window_hour" {
  description = "Maintenance window hour (UTC)"
  type        = number
  default     = 3
}

variable "db_deletion_protection" {
  description = "Prevent accidental deletion of Cloud SQL"
  type        = bool
  default     = true
}

# ---------- Networking ----------

variable "custom_domain" {
  description = "Optional custom domain"
  type        = string
  default     = ""
}

variable "enable_waf" {
  description = "Enable Cloud Armor WAF + Global Load Balancer"
  type        = bool
  default     = false
}

# ---------- N8N ----------

variable "n8n_encryption_key" {
  description = "Encryption key for N8N credentials. Empty = auto-generate."
  type        = string
  default     = ""
  sensitive   = true
}

variable "n8n_webhook_url" {
  description = "Optional external webhook URL"
  type        = string
  default     = ""
}

# ---------- Labels ----------

variable "labels" {
  description = "Labels for all resources"
  type        = map(string)
  default = {
    managed-by  = "terraform"
    application = "n8n"
  }
}
