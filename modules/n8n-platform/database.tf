# -----------------------------------------------------------------------------
# database.tf - Cloud SQL PostgreSQL
# -----------------------------------------------------------------------------

resource "google_sql_database_instance" "this" {
  project          = google_project.this.project_id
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

    user_labels = local.labels
  }

  lifecycle {
    precondition {
      condition     = !var.db_backup_point_in_time_recovery || var.db_backup_enabled
      error_message = "db_backup_point_in_time_recovery requires db_backup_enabled = true."
    }
  }

  depends_on = [google_project_service.apis["sqladmin.googleapis.com"]]
}

resource "google_sql_database" "this" {
  project  = google_project.this.project_id
  name     = var.db_name
  instance = google_sql_database_instance.this.name
}

resource "google_sql_user" "this" {
  project  = google_project.this.project_id
  name     = var.db_user
  instance = google_sql_database_instance.this.name
  password = local.db_password

  deletion_policy = "ABANDON"
}
