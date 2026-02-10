# -----------------------------------------------------------------------------
# variables.tf - All input variables for the N8N GCP infrastructure
# -----------------------------------------------------------------------------

# ---------- Organization & Billing ----------

variable "org_id" {
  description = "GCP Organization ID where the project will be created"
  type        = string

  validation {
    condition     = can(regex("^[0-9]+$", var.org_id))
    error_message = "org_id must be a numeric string."
  }
}

variable "billing_account" {
  description = "GCP Billing Account ID to link to the new project"
  type        = string

  validation {
    condition     = can(regex("^[A-Z0-9]{6}-[A-Z0-9]{6}-[A-Z0-9]{6}$", var.billing_account))
    error_message = "billing_account must follow the format XXXXXX-XXXXXX-XXXXXX."
  }
}

variable "folder_id" {
  description = "Optional GCP Folder ID to place the project under. Leave empty to create under the organization root."
  type        = string
  default     = ""
}

# ---------- Project ----------

variable "project_id" {
  description = "Unique GCP project ID for the N8N infrastructure"
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.project_id))
    error_message = "project_id must be 6-30 lowercase letters, digits, or hyphens, starting with a letter."
  }
}

variable "project_name" {
  description = "Human-readable display name for the GCP project"
  type        = string
  default     = "N8N Automation Platform"
}

variable "region" {
  description = "GCP region for all resources"
  type        = string
  default     = "southamerica-east1"
}

# ---------- Application ----------

variable "app_name" {
  description = "Application name used as prefix for resource naming"
  type        = string
  default     = "n8n"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,20}$", var.app_name))
    error_message = "app_name must be lowercase alphanumeric with optional hyphens, max 20 chars."
  }
}

variable "n8n_image" {
  description = "Full Docker image path override. Leave empty to use the Artifact Registry mirror (recommended, avoids Docker Hub rate limits)."
  type        = string
  default     = ""
}

variable "n8n_image_tag" {
  description = "N8N image tag (used when n8n_image is empty). Pin to a specific version in production."
  type        = string
  default     = "latest"
}

# ---------- Cloud Run ----------

variable "cloud_run_min_instances" {
  description = "Minimum number of Cloud Run instances (set >= 1 to avoid cold starts)"
  type        = number
  default     = 1

  validation {
    condition     = var.cloud_run_min_instances >= 0 && var.cloud_run_min_instances <= 100
    error_message = "cloud_run_min_instances must be between 0 and 100."
  }
}

variable "cloud_run_max_instances" {
  description = "Maximum number of Cloud Run instances for autoscaling"
  type        = number
  default     = 5

  validation {
    condition     = var.cloud_run_max_instances >= 1 && var.cloud_run_max_instances <= 100
    error_message = "cloud_run_max_instances must be between 1 and 100."
  }
}

variable "cloud_run_cpu" {
  description = "CPU allocation per Cloud Run instance (e.g., '1', '2')"
  type        = string
  default     = "1"
}

variable "cloud_run_memory" {
  description = "Memory allocation per Cloud Run instance (e.g., '512Mi', '1Gi', '2Gi')"
  type        = string
  default     = "1Gi"
}

variable "cloud_run_cpu_boost" {
  description = "Enable CPU boost during instance startup to reduce cold start latency"
  type        = bool
  default     = true
}

variable "cloud_run_ingress" {
  description = "Ingress setting for Cloud Run (INGRESS_TRAFFIC_ALL, INGRESS_TRAFFIC_INTERNAL_ONLY, INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER)"
  type        = string
  default     = "INGRESS_TRAFFIC_ALL"

  validation {
    condition     = contains(["INGRESS_TRAFFIC_ALL", "INGRESS_TRAFFIC_INTERNAL_ONLY", "INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER"], var.cloud_run_ingress)
    error_message = "cloud_run_ingress must be one of: INGRESS_TRAFFIC_ALL, INGRESS_TRAFFIC_INTERNAL_ONLY, INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER."
  }
}

# ---------- Cloud SQL ----------

variable "db_tier" {
  description = "Cloud SQL machine tier (db-f1-micro for dev/test, db-custom-2-7680 for production)"
  type        = string
  default     = "db-custom-2-7680"
}

variable "db_name" {
  description = "PostgreSQL database name for N8N"
  type        = string
  default     = "n8n"
}

variable "db_user" {
  description = "PostgreSQL user name for N8N"
  type        = string
  default     = "n8n"
}

variable "db_disk_size" {
  description = "Cloud SQL disk size in GB"
  type        = number
  default     = 20
}

variable "db_disk_autoresize" {
  description = "Enable automatic disk resize for Cloud SQL"
  type        = bool
  default     = true
}

variable "db_availability_type" {
  description = "Cloud SQL availability type (ZONAL for dev/test, REGIONAL for production HA)"
  type        = string
  default     = "REGIONAL"

  validation {
    condition     = contains(["ZONAL", "REGIONAL"], var.db_availability_type)
    error_message = "db_availability_type must be ZONAL or REGIONAL."
  }
}

variable "db_backup_enabled" {
  description = "Enable automated backups for Cloud SQL"
  type        = bool
  default     = true
}

variable "db_backup_point_in_time_recovery" {
  description = "Enable point-in-time recovery for Cloud SQL (requires backup to be enabled)"
  type        = bool
  default     = true
}

variable "db_maintenance_window_day" {
  description = "Day of the week for Cloud SQL maintenance window (1=Monday, 7=Sunday)"
  type        = number
  default     = 7
}

variable "db_maintenance_window_hour" {
  description = "Hour of the day (UTC) for Cloud SQL maintenance window"
  type        = number
  default     = 3
}

variable "db_deletion_protection" {
  description = "Prevent accidental deletion of the Cloud SQL instance"
  type        = bool
  default     = true
}

# ---------- Networking ----------

variable "custom_domain" {
  description = "Optional custom domain for the Cloud Run service. Leave empty to use the default Cloud Run URL."
  type        = string
  default     = ""
}

variable "enable_waf" {
  description = "Enable Cloud Armor WAF + Global Load Balancer in front of Cloud Run. Requires custom_domain to be set. Adds DDoS protection and OWASP Top 10 rules."
  type        = bool
  default     = false
}

# ---------- N8N Configuration ----------

variable "n8n_encryption_key" {
  description = "Encryption key for N8N credentials. If empty, one will be auto-generated. Store this securely."
  type        = string
  default     = ""
  sensitive   = true
}

variable "n8n_webhook_url" {
  description = "Optional external webhook URL for N8N. If empty, uses the Cloud Run service URL."
  type        = string
  default     = ""
}

# ---------- Labels ----------

variable "labels" {
  description = "Labels to apply to all resources for organization and cost tracking"
  type        = map(string)
  default = {
    managed-by  = "terraform"
    application = "n8n"
    environment = "production"
  }
}
