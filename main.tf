# =============================================================================
# main.tf - N8N on Google Cloud Platform (Cloud Run v2 + Cloud SQL + Secret Manager)
# =============================================================================
#
# Architecture:
#   GCP Project (new) -> Cloud Run v2 (n8n container)
#                     -> Cloud SQL PostgreSQL (private, Cloud SQL connector)
#                     -> Secret Manager (DB password, encryption key)
#                     -> Dedicated Service Account (least-privilege IAM)
#
# =============================================================================

# -----------------------------------------------------------------------------
# 1. PROJECT - Create a new GCP project and link billing
# -----------------------------------------------------------------------------

resource "google_project" "n8n" {
  name            = var.project_name
  project_id      = var.project_id
  org_id          = var.folder_id == "" ? var.org_id : null
  folder_id       = var.folder_id != "" ? var.folder_id : null
  billing_account = var.billing_account

  labels = var.labels

  deletion_policy = "PREVENT"
}

# -----------------------------------------------------------------------------
# 2. APIS - Enable required Google Cloud APIs
# -----------------------------------------------------------------------------

locals {
  required_apis = [
    "run.googleapis.com",
    "sqladmin.googleapis.com",
    "secretmanager.googleapis.com",
    "compute.googleapis.com",
    "iam.googleapis.com",
    "cloudresourcemanager.googleapis.com",
    "storage.googleapis.com",
    "artifactregistry.googleapis.com",
  ]
}

resource "google_project_service" "apis" {
  for_each = toset(local.required_apis)

  project = google_project.n8n.project_id
  service = each.value

  disable_dependent_services = false
  disable_on_destroy         = false
}

# -----------------------------------------------------------------------------
# 3. SERVICE ACCOUNT - Dedicated identity for Cloud Run (least privilege)
# -----------------------------------------------------------------------------

resource "google_service_account" "cloud_run" {
  project      = google_project.n8n.project_id
  account_id   = "${var.app_name}-cloud-run-sa"
  display_name = "Cloud Run Service Account for ${var.app_name}"
  description  = "Dedicated service account for the N8N Cloud Run service"

  depends_on = [google_project_service.apis["iam.googleapis.com"]]
}

# Cloud SQL Client - allows connecting to Cloud SQL via the Cloud SQL Auth Proxy / connector
resource "google_project_iam_member" "cloud_run_sql_client" {
  project = google_project.n8n.project_id
  role    = "roles/cloudsql.client"
  member  = "serviceAccount:${google_service_account.cloud_run.email}"
}

# Secret Manager Accessor - allows reading secrets mounted as env vars
resource "google_project_iam_member" "cloud_run_secret_accessor" {
  project = google_project.n8n.project_id
  role    = "roles/secretmanager.secretAccessor"
  member  = "serviceAccount:${google_service_account.cloud_run.email}"
}

# Cloud Trace Agent - allows writing traces for observability
resource "google_project_iam_member" "cloud_run_trace_agent" {
  project = google_project.n8n.project_id
  role    = "roles/cloudtrace.agent"
  member  = "serviceAccount:${google_service_account.cloud_run.email}"
}

# Logging Writer - allows writing application logs
resource "google_project_iam_member" "cloud_run_log_writer" {
  project = google_project.n8n.project_id
  role    = "roles/logging.logWriter"
  member  = "serviceAccount:${google_service_account.cloud_run.email}"
}

# Metrics Writer - allows writing custom metrics
resource "google_project_iam_member" "cloud_run_metrics_writer" {
  project = google_project.n8n.project_id
  role    = "roles/monitoring.metricWriter"
  member  = "serviceAccount:${google_service_account.cloud_run.email}"
}

# -----------------------------------------------------------------------------
# 4. RANDOM PASSWORDS - Generate secure credentials
# -----------------------------------------------------------------------------

resource "random_password" "db_password" {
  length  = 32
  special = true
  # Avoid characters that can cause issues in connection strings
  override_special = "!#$%&*()-_=+[]{}|:,.<>?"
}

resource "random_password" "n8n_encryption_key" {
  length  = 32
  special = false
}

locals {
  db_password        = random_password.db_password.result
  n8n_encryption_key = var.n8n_encryption_key != "" ? var.n8n_encryption_key : random_password.n8n_encryption_key.result

  # Image resolution: user override > Artifact Registry mirror
  n8n_image = var.n8n_image != "" ? var.n8n_image : "${var.region}-docker.pkg.dev/${var.project_id}/docker-hub/n8nio/n8n:${var.n8n_image_tag}"
}

# -----------------------------------------------------------------------------
# 5. SECRET MANAGER - Store sensitive credentials securely
# -----------------------------------------------------------------------------

# -- Database password secret --
resource "google_secret_manager_secret" "db_password" {
  project   = google_project.n8n.project_id
  secret_id = "${var.app_name}-db-password"

  labels = var.labels

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis["secretmanager.googleapis.com"]]
}

resource "google_secret_manager_secret_version" "db_password" {
  secret      = google_secret_manager_secret.db_password.id
  secret_data = local.db_password
}

# -- N8N encryption key secret --
resource "google_secret_manager_secret" "n8n_encryption_key" {
  project   = google_project.n8n.project_id
  secret_id = "${var.app_name}-encryption-key"

  labels = var.labels

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis["secretmanager.googleapis.com"]]
}

resource "google_secret_manager_secret_version" "n8n_encryption_key" {
  secret      = google_secret_manager_secret.n8n_encryption_key.id
  secret_data = local.n8n_encryption_key
}

# -----------------------------------------------------------------------------
# 6. ARTIFACT REGISTRY - Docker Hub mirror (avoids rate limits)
# -----------------------------------------------------------------------------
# Remote repository that caches Docker Hub images locally in your project.
# First pull proxies to Docker Hub; subsequent pulls use the cache.
# Cloud Run pulls from here instead of Docker Hub directly.
# -----------------------------------------------------------------------------

resource "google_artifact_registry_repository" "docker_hub" {
  project       = google_project.n8n.project_id
  location      = var.region
  repository_id = "docker-hub"
  description   = "Remote repository mirroring Docker Hub (avoids rate limits)"
  format        = "DOCKER"
  mode          = "REMOTE_REPOSITORY"

  remote_repository_config {
    docker_repository {
      public_repository = "DOCKER_HUB"
    }
  }

  labels = var.labels

  depends_on = [google_project_service.apis["artifactregistry.googleapis.com"]]
}

# -----------------------------------------------------------------------------
# 7. CLOUD SQL - PostgreSQL instance with secure configuration
# -----------------------------------------------------------------------------

resource "google_sql_database_instance" "n8n" {
  project          = google_project.n8n.project_id
  name             = "${var.app_name}-postgres"
  database_version = "POSTGRES_15"
  region           = var.region

  deletion_protection = var.db_deletion_protection

  settings {
    tier              = var.db_tier
    disk_size         = var.db_disk_size
    disk_autoresize   = var.db_disk_autoresize
    availability_type = var.db_availability_type
    edition           = "ENTERPRISE"

    # Require SSL for all connections
    ip_configuration {
      ipv4_enabled = true
      ssl_mode     = "ENCRYPTED_ONLY"
    }

    backup_configuration {
      enabled                        = var.db_backup_enabled
      point_in_time_recovery_enabled = var.db_backup_point_in_time_recovery
      start_time                     = "02:00"
      location                       = var.region

      backup_retention_settings {
        retained_backups = 30
        retention_unit   = "COUNT"
      }
    }

    maintenance_window {
      day          = var.db_maintenance_window_day
      hour         = var.db_maintenance_window_hour
      update_track = "stable"
    }

    database_flags {
      name  = "max_connections"
      value = "100"
    }

    database_flags {
      name  = "log_checkpoints"
      value = "on"
    }

    database_flags {
      name  = "log_connections"
      value = "on"
    }

    database_flags {
      name  = "log_disconnections"
      value = "on"
    }

    insights_config {
      query_insights_enabled  = true
      query_plans_per_minute  = 5
      query_string_length     = 1024
      record_application_tags = true
      record_client_address   = false
    }

    user_labels = var.labels
  }

  depends_on = [google_project_service.apis["sqladmin.googleapis.com"]]
}

# -- Dedicated database --
resource "google_sql_database" "n8n" {
  project  = google_project.n8n.project_id
  name     = var.db_name
  instance = google_sql_database_instance.n8n.name
}

# -- Dedicated database user --
resource "google_sql_user" "n8n" {
  project  = google_project.n8n.project_id
  name     = var.db_user
  instance = google_sql_database_instance.n8n.name
  password = local.db_password

  deletion_policy = "ABANDON"
}

# -----------------------------------------------------------------------------
# 8. CLOUD RUN v2 - N8N application service
# -----------------------------------------------------------------------------

resource "google_cloud_run_v2_service" "n8n" {
  provider = google-beta
  project  = google_project.n8n.project_id
  name     = var.app_name
  location = var.region

  # When WAF is enabled, only accept traffic from the Global Load Balancer
  ingress = var.enable_waf ? "INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER" : var.cloud_run_ingress

  labels = var.labels

  template {
    service_account = google_service_account.cloud_run.email

    scaling {
      min_instance_count = var.cloud_run_min_instances
      max_instance_count = var.cloud_run_max_instances
    }

    # Cloud SQL connection via built-in Cloud SQL connector (sidecar proxy)
    volumes {
      name = "cloudsql"
      cloud_sql_instance {
        instances = [google_sql_database_instance.n8n.connection_name]
      }
    }

    containers {
      image = local.n8n_image

      resources {
        limits = {
          cpu    = var.cloud_run_cpu
          memory = var.cloud_run_memory
        }
        cpu_idle          = false
        startup_cpu_boost = var.cloud_run_cpu_boost
      }

      ports {
        container_port = 5678
      }

      # -- N8N core configuration --
      env {
        name  = "N8N_PORT"
        value = "5678"
      }

      env {
        name  = "N8N_PROTOCOL"
        value = "https"
      }

      env {
        name  = "NODE_ENV"
        value = "production"
      }

      env {
        name  = "GENERIC_TIMEZONE"
        value = "America/Sao_Paulo"
      }

      env {
        name  = "N8N_LOG_LEVEL"
        value = "info"
      }

      env {
        name  = "N8N_LOG_OUTPUT"
        value = "console"
      }

      env {
        name  = "N8N_DIAGNOSTICS_ENABLED"
        value = "false"
      }

      env {
        name  = "N8N_PERSONALIZATION_ENABLED"
        value = "false"
      }

      # -- Webhook URL (uses Cloud Run URL if not specified) --
      dynamic "env" {
        for_each = var.n8n_webhook_url != "" ? [var.n8n_webhook_url] : (var.custom_domain != "" ? ["https://${var.custom_domain}"] : [])
        content {
          name  = "WEBHOOK_URL"
          value = env.value
        }
      }

      # -- Database configuration (Cloud SQL via Unix socket) --
      env {
        name  = "DB_TYPE"
        value = "postgresdb"
      }

      env {
        name  = "DB_POSTGRESDB_HOST"
        value = "/cloudsql/${google_sql_database_instance.n8n.connection_name}"
      }

      env {
        name  = "DB_POSTGRESDB_PORT"
        value = "5432"
      }

      env {
        name  = "DB_POSTGRESDB_DATABASE"
        value = var.db_name
      }

      env {
        name  = "DB_POSTGRESDB_USER"
        value = var.db_user
      }

      # Database password from Secret Manager
      env {
        name = "DB_POSTGRESDB_PASSWORD"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.db_password.secret_id
            version = "latest"
          }
        }
      }

      # N8N encryption key from Secret Manager
      env {
        name = "N8N_ENCRYPTION_KEY"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.n8n_encryption_key.secret_id
            version = "latest"
          }
        }
      }

      # -- Execution settings --
      env {
        name  = "EXECUTIONS_MODE"
        value = "regular"
      }

      env {
        name  = "EXECUTIONS_DATA_PRUNE"
        value = "true"
      }

      env {
        name  = "EXECUTIONS_DATA_MAX_AGE"
        value = "336"
      }

      # Mount the Cloud SQL socket volume
      volume_mounts {
        name       = "cloudsql"
        mount_path = "/cloudsql"
      }

      # Startup probe - N8N can be slow to start on first boot
      startup_probe {
        http_get {
          path = "/healthz"
          port = 5678
        }
        initial_delay_seconds = 10
        period_seconds        = 10
        failure_threshold     = 12
        timeout_seconds       = 5
      }

      # Liveness probe
      liveness_probe {
        http_get {
          path = "/healthz"
          port = 5678
        }
        period_seconds    = 30
        failure_threshold = 3
        timeout_seconds   = 5
      }
    }

    # Request timeout (10 minutes for long-running workflows)
    timeout = "600s"

    # Enforce max instance request concurrency
    # N8N is single-threaded Node.js; 40 avoids event loop saturation
    max_instance_request_concurrency = 40

    labels = var.labels
  }

  # Ensure smooth deployments
  traffic {
    type    = "TRAFFIC_TARGET_ALLOCATION_TYPE_LATEST"
    percent = 100
  }

  depends_on = [
    google_project_service.apis["run.googleapis.com"],
    google_secret_manager_secret_version.db_password,
    google_secret_manager_secret_version.n8n_encryption_key,
    google_sql_database.n8n,
    google_sql_user.n8n,
    google_project_iam_member.cloud_run_sql_client,
    google_project_iam_member.cloud_run_secret_accessor,
    google_artifact_registry_repository.docker_hub,
  ]
}

# -----------------------------------------------------------------------------
# 9. IAM - Allow unauthenticated access to Cloud Run (N8N has its own auth)
# -----------------------------------------------------------------------------
# N8N manages its own user authentication. Cloud Run must accept
# unauthenticated HTTP requests so users can reach the N8N UI and webhooks.
# For additional security, use a Load Balancer with IAP in front of Cloud Run.

resource "google_cloud_run_v2_service_iam_member" "public_access" {
  project  = google_cloud_run_v2_service.n8n.project
  location = google_cloud_run_v2_service.n8n.location
  name     = google_cloud_run_v2_service.n8n.name
  role     = "roles/run.invoker"
  member   = "allUsers"
}

# -----------------------------------------------------------------------------
# 10. GCS BUCKET - Terraform remote state storage (created inside the new project)
# -----------------------------------------------------------------------------
# This bucket is created by Terraform itself during Phase 1 (local state).
# After Phase 1, the bootstrap script migrates the state into this bucket.
# See bootstrap.sh for the full automated flow.
# -----------------------------------------------------------------------------

resource "google_storage_bucket" "terraform_state" {
  project  = google_project.n8n.project_id
  name     = "${var.project_id}-tfstate"
  location = var.region

  # Prevent accidental deletion of the state bucket
  force_destroy = false

  # Enable versioning so we can recover previous state files
  versioning {
    enabled = true
  }

  # Lifecycle rule: delete non-current versions after 30 days
  lifecycle_rule {
    condition {
      num_newer_versions = 5
    }
    action {
      type = "Delete"
    }
  }

  # Uniform bucket-level access (recommended by Google)
  uniform_bucket_level_access = true

  labels = var.labels

  depends_on = [google_project_service.apis["storage.googleapis.com"]]
}

# -----------------------------------------------------------------------------
# 11. CUSTOM DOMAIN MAPPING (optional, only when WAF/LB is NOT enabled)
# -----------------------------------------------------------------------------
# When enable_waf = true, the domain is handled by the Global Load Balancer
# (see loadbalancer.tf) and this resource is skipped.
# -----------------------------------------------------------------------------

resource "google_cloud_run_domain_mapping" "custom_domain" {
  count = var.custom_domain != "" && !var.enable_waf ? 1 : 0

  project  = google_project.n8n.project_id
  location = var.region
  name     = var.custom_domain

  metadata {
    namespace = google_project.n8n.project_id
    labels    = var.labels
  }

  spec {
    route_name = google_cloud_run_v2_service.n8n.name
  }

  depends_on = [google_cloud_run_v2_service.n8n]
}
