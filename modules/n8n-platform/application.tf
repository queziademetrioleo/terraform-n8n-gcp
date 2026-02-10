# -----------------------------------------------------------------------------
# application.tf - Cloud Run v2 service running N8N
# -----------------------------------------------------------------------------

locals {
  # Image resolution: user override > Artifact Registry mirror
  n8n_image = var.n8n_image != "" ? var.n8n_image : "${var.region}-docker.pkg.dev/${var.project_id}/docker-hub/n8nio/n8n:${var.n8n_image_tag}"

  # Merge user labels with environment
  labels = merge(var.labels, {
    environment = var.environment
  })
}

resource "google_cloud_run_v2_service" "this" {
  provider = google-beta
  project  = google_project.this.project_id
  name     = var.app_name
  location = var.region

  # When WAF is enabled, only accept traffic from the Global Load Balancer
  ingress = var.enable_waf ? "INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER" : var.cloud_run_ingress

  labels = local.labels

  template {
    service_account = google_service_account.cloud_run.email

    scaling {
      min_instance_count = var.cloud_run_min_instances
      max_instance_count = var.cloud_run_max_instances
    }

    # Cloud SQL connection via built-in connector (Unix socket)
    volumes {
      name = "cloudsql"
      cloud_sql_instance {
        instances = [google_sql_database_instance.this.connection_name]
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

      # Webhook URL (auto-detected if not set)
      dynamic "env" {
        for_each = var.n8n_webhook_url != "" ? [var.n8n_webhook_url] : (var.custom_domain != "" ? ["https://${var.custom_domain}"] : [])
        content {
          name  = "WEBHOOK_URL"
          value = env.value
        }
      }

      # -- Database (Cloud SQL via Unix socket) --
      env {
        name  = "DB_TYPE"
        value = "postgresdb"
      }
      env {
        name  = "DB_POSTGRESDB_HOST"
        value = "/cloudsql/${google_sql_database_instance.this.connection_name}"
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

      # Secrets from Secret Manager
      env {
        name = "DB_POSTGRESDB_PASSWORD"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.db_password.secret_id
            version = "latest"
          }
        }
      }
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

      volume_mounts {
        name       = "cloudsql"
        mount_path = "/cloudsql"
      }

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

    timeout = "600s"

    # N8N is single-threaded Node.js; 40 avoids event loop saturation
    max_instance_request_concurrency = 40

    labels = local.labels
  }

  traffic {
    type    = "TRAFFIC_TARGET_ALLOCATION_TYPE_LATEST"
    percent = 100
  }

  depends_on = [
    google_project_service.apis["run.googleapis.com"],
    google_secret_manager_secret_version.db_password,
    google_secret_manager_secret_version.n8n_encryption_key,
    google_sql_database.this,
    google_sql_user.this,
    google_project_iam_member.cloud_run_sql_client,
    google_project_iam_member.cloud_run_secret_accessor,
    google_artifact_registry_repository.docker_hub,
  ]
}

# -- Allow unauthenticated access (N8N has its own auth) --
resource "google_cloud_run_v2_service_iam_member" "public_access" {
  project  = google_cloud_run_v2_service.this.project
  location = google_cloud_run_v2_service.this.location
  name     = google_cloud_run_v2_service.this.name
  role     = "roles/run.invoker"
  member   = "allUsers"
}

# -- Custom domain mapping (only without WAF; WAF uses GCLB) --
resource "google_cloud_run_domain_mapping" "custom_domain" {
  count = var.custom_domain != "" && !var.enable_waf ? 1 : 0

  project  = google_project.this.project_id
  location = var.region
  name     = var.custom_domain

  metadata {
    namespace = google_project.this.project_id
    labels    = local.labels
  }

  spec {
    route_name = google_cloud_run_v2_service.this.name
  }

  depends_on = [google_cloud_run_v2_service.this]
}
