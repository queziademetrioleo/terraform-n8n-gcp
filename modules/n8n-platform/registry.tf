# -----------------------------------------------------------------------------
# registry.tf - Artifact Registry Docker Hub mirror
# -----------------------------------------------------------------------------
# Remote repository that caches Docker Hub images locally in your project.
# First pull proxies to Docker Hub; subsequent pulls use the cache.
# -----------------------------------------------------------------------------

resource "google_artifact_registry_repository" "docker_hub" {
  project       = google_project.this.project_id
  location      = var.region
  repository_id = "docker-hub"
  description   = "Remote repository mirroring Docker Hub (${var.environment})"
  format        = "DOCKER"
  mode          = "REMOTE_REPOSITORY"

  remote_repository_config {
    docker_repository {
      public_repository = "DOCKER_HUB"
    }
  }

  labels = local.labels

  depends_on = [google_project_service.apis["artifactregistry.googleapis.com"]]
}
