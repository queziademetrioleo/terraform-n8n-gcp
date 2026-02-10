# -----------------------------------------------------------------------------
# secrets.tf - Password generation and Secret Manager
# -----------------------------------------------------------------------------

resource "random_password" "db_password" {
  length           = 32
  special          = true
  override_special = "!#$%&*()-_=+[]{}|:,.<>?"
}

resource "random_password" "n8n_encryption_key" {
  length  = 32
  special = false
}

locals {
  db_password        = random_password.db_password.result
  n8n_encryption_key = var.n8n_encryption_key != "" ? var.n8n_encryption_key : random_password.n8n_encryption_key.result
}

# -- Database password --
resource "google_secret_manager_secret" "db_password" {
  project   = google_project.this.project_id
  secret_id = "${var.app_name}-db-password"

  labels = local.labels

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis["secretmanager.googleapis.com"]]
}

resource "google_secret_manager_secret_version" "db_password" {
  secret      = google_secret_manager_secret.db_password.id
  secret_data = local.db_password
}

# -- N8N encryption key --
resource "google_secret_manager_secret" "n8n_encryption_key" {
  project   = google_project.this.project_id
  secret_id = "${var.app_name}-encryption-key"

  labels = local.labels

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis["secretmanager.googleapis.com"]]
}

resource "google_secret_manager_secret_version" "n8n_encryption_key" {
  secret      = google_secret_manager_secret.n8n_encryption_key.id
  secret_data = local.n8n_encryption_key
}
