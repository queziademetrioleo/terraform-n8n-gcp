# -----------------------------------------------------------------------------
# loadbalancer.tf - Cloud Armor WAF + Global Load Balancer
# -----------------------------------------------------------------------------
# Created when: var.enable_waf = true (requires custom_domain)
#
# Flow: Internet -> GCLB (static IP) -> Cloud Armor WAF -> Cloud Run
#       HTTP:80 redirects to HTTPS:443
#       All OWASP rules start in preview mode (log-only)
# -----------------------------------------------------------------------------

# -- Static IP --
resource "google_compute_global_address" "this" {
  count   = var.enable_waf ? 1 : 0
  project = google_project.this.project_id
  name    = "${var.app_name}-lb-ip"

  depends_on = [google_project_service.apis["compute.googleapis.com"]]
}

# -- Cloud Armor WAF policy --
resource "google_compute_security_policy" "this" {
  count   = var.enable_waf ? 1 : 0
  project = google_project.this.project_id
  name    = "${var.app_name}-waf-policy"

  rule {
    action   = "allow"
    priority = 2147483647
    match {
      versioned_expr = "SRC_IPS_V1"
      config {
        src_ip_ranges = ["*"]
      }
    }
    description = "Default: allow all traffic"
  }

  rule {
    action   = "deny(403)"
    priority = 1000
    preview  = true
    match {
      expr { expression = "evaluatePreconfiguredWaf('sqli-v33-stable')" }
    }
    description = "OWASP: SQL injection"
  }

  rule {
    action   = "deny(403)"
    priority = 1001
    preview  = true
    match {
      expr { expression = "evaluatePreconfiguredWaf('xss-v33-stable')" }
    }
    description = "OWASP: Cross-site scripting"
  }

  rule {
    action   = "deny(403)"
    priority = 1002
    preview  = true
    match {
      expr { expression = "evaluatePreconfiguredWaf('lfi-v33-stable')" }
    }
    description = "OWASP: Local file inclusion"
  }

  rule {
    action   = "deny(403)"
    priority = 1003
    preview  = true
    match {
      expr { expression = "evaluatePreconfiguredWaf('rfi-v33-stable')" }
    }
    description = "OWASP: Remote file inclusion"
  }

  rule {
    action   = "deny(403)"
    priority = 1004
    preview  = true
    match {
      expr { expression = "evaluatePreconfiguredWaf('rce-v33-stable')" }
    }
    description = "OWASP: Remote code execution"
  }

  rule {
    action   = "deny(403)"
    priority = 1005
    preview  = true
    match {
      expr { expression = "evaluatePreconfiguredWaf('scannerdetection-v33-stable')" }
    }
    description = "OWASP: Scanner detection"
  }

  rule {
    action   = "deny(403)"
    priority = 1006
    preview  = true
    match {
      expr { expression = "evaluatePreconfiguredWaf('protocolattack-v33-stable')" }
    }
    description = "OWASP: Protocol attacks"
  }

  rule {
    action   = "deny(403)"
    priority = 1007
    preview  = true
    match {
      expr { expression = "evaluatePreconfiguredWaf('sessionfixation-v33-stable')" }
    }
    description = "OWASP: Session fixation"
  }

  depends_on = [google_project_service.apis["compute.googleapis.com"]]
}

# -- Serverless NEG --
resource "google_compute_region_network_endpoint_group" "this" {
  count                 = var.enable_waf ? 1 : 0
  project               = google_project.this.project_id
  name                  = "${var.app_name}-serverless-neg"
  network_endpoint_type = "SERVERLESS"
  region                = var.region

  cloud_run {
    service = google_cloud_run_v2_service.this.name
  }
}

# -- Backend service --
resource "google_compute_backend_service" "this" {
  count   = var.enable_waf ? 1 : 0
  project = google_project.this.project_id
  name    = "${var.app_name}-backend"

  protocol        = "HTTPS"
  timeout_sec     = 600
  security_policy = google_compute_security_policy.this[0].id

  backend {
    group = google_compute_region_network_endpoint_group.this[0].id
  }

  log_config {
    enable      = true
    sample_rate = 1.0
  }
}

# -- URL map (HTTPS) --
resource "google_compute_url_map" "this" {
  count           = var.enable_waf ? 1 : 0
  project         = google_project.this.project_id
  name            = "${var.app_name}-url-map"
  default_service = google_compute_backend_service.this[0].id
}

# -- Managed SSL certificate --
resource "google_compute_managed_ssl_certificate" "this" {
  count   = var.enable_waf ? 1 : 0
  project = google_project.this.project_id
  name    = "${var.app_name}-ssl-cert"

  managed {
    domains = [var.custom_domain]
  }

  lifecycle {
    precondition {
      condition     = var.custom_domain != ""
      error_message = "custom_domain must be set when enable_waf is true."
    }
  }
}

# -- HTTPS proxy + forwarding rule --
resource "google_compute_target_https_proxy" "this" {
  count            = var.enable_waf ? 1 : 0
  project          = google_project.this.project_id
  name             = "${var.app_name}-https-proxy"
  url_map          = google_compute_url_map.this[0].id
  ssl_certificates = [google_compute_managed_ssl_certificate.this[0].id]
}

resource "google_compute_global_forwarding_rule" "https" {
  count      = var.enable_waf ? 1 : 0
  project    = google_project.this.project_id
  name       = "${var.app_name}-https-rule"
  target     = google_compute_target_https_proxy.this[0].id
  ip_address = google_compute_global_address.this[0].id
  port_range = "443"
  labels     = local.labels
}

# -- HTTP -> HTTPS redirect --
resource "google_compute_url_map" "https_redirect" {
  count   = var.enable_waf ? 1 : 0
  project = google_project.this.project_id
  name    = "${var.app_name}-http-redirect"

  default_url_redirect {
    https_redirect         = true
    redirect_response_code = "MOVED_PERMANENTLY_DEFAULT"
    strip_query            = false
  }
}

resource "google_compute_target_http_proxy" "redirect" {
  count   = var.enable_waf ? 1 : 0
  project = google_project.this.project_id
  name    = "${var.app_name}-http-proxy"
  url_map = google_compute_url_map.https_redirect[0].id
}

resource "google_compute_global_forwarding_rule" "http_redirect" {
  count      = var.enable_waf ? 1 : 0
  project    = google_project.this.project_id
  name       = "${var.app_name}-http-redirect-rule"
  target     = google_compute_target_http_proxy.redirect[0].id
  ip_address = google_compute_global_address.this[0].id
  port_range = "80"
  labels     = local.labels
}
