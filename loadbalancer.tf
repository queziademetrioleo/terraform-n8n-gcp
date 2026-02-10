# =============================================================================
# loadbalancer.tf - Cloud Armor WAF + Global Load Balancer for Cloud Run
# =============================================================================
#
# Created when: var.enable_waf = true AND var.custom_domain is set
#
# Architecture:
#   Internet → Global LB (static IP) → Cloud Armor WAF → Cloud Run
#              ↳ Managed SSL cert        ↳ OWASP rules
#              ↳ HTTP→HTTPS redirect     ↳ Preview mode (log only)
#
# This replaces direct Cloud Run access with a hardened entry point.
# Cloud Run ingress is set to INTERNAL_LOAD_BALANCER (direct URL returns 403).
# =============================================================================

# -----------------------------------------------------------------------------
# Static global IP address
# -----------------------------------------------------------------------------

resource "google_compute_global_address" "n8n" {
  count = var.enable_waf ? 1 : 0

  project = google_project.n8n.project_id
  name    = "${var.app_name}-lb-ip"

  depends_on = [google_project_service.apis["compute.googleapis.com"]]
}

# -----------------------------------------------------------------------------
# Cloud Armor security policy - OWASP Top 10 WAF rules
# -----------------------------------------------------------------------------
# All rules start in PREVIEW mode (log-only, no blocking).
# After monitoring logs in Cloud Logging, set preview = false to enforce.
# Check logs: resource.type="network_security_policy"
# -----------------------------------------------------------------------------

resource "google_compute_security_policy" "n8n" {
  count = var.enable_waf ? 1 : 0

  project = google_project.n8n.project_id
  name    = "${var.app_name}-waf-policy"

  # Default rule: allow all traffic (WAF rules filter before this)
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

  # SQL Injection protection
  rule {
    action   = "deny(403)"
    priority = 1000
    preview  = true
    match {
      expr {
        expression = "evaluatePreconfiguredWaf('sqli-v33-stable')"
      }
    }
    description = "OWASP: Block SQL injection attempts"
  }

  # Cross-Site Scripting (XSS) protection
  rule {
    action   = "deny(403)"
    priority = 1001
    preview  = true
    match {
      expr {
        expression = "evaluatePreconfiguredWaf('xss-v33-stable')"
      }
    }
    description = "OWASP: Block XSS attempts"
  }

  # Local File Inclusion protection
  rule {
    action   = "deny(403)"
    priority = 1002
    preview  = true
    match {
      expr {
        expression = "evaluatePreconfiguredWaf('lfi-v33-stable')"
      }
    }
    description = "OWASP: Block local file inclusion"
  }

  # Remote File Inclusion protection
  rule {
    action   = "deny(403)"
    priority = 1003
    preview  = true
    match {
      expr {
        expression = "evaluatePreconfiguredWaf('rfi-v33-stable')"
      }
    }
    description = "OWASP: Block remote file inclusion"
  }

  # Remote Code Execution protection
  rule {
    action   = "deny(403)"
    priority = 1004
    preview  = true
    match {
      expr {
        expression = "evaluatePreconfiguredWaf('rce-v33-stable')"
      }
    }
    description = "OWASP: Block remote code execution"
  }

  # Scanner detection
  rule {
    action   = "deny(403)"
    priority = 1005
    preview  = true
    match {
      expr {
        expression = "evaluatePreconfiguredWaf('scannerdetection-v33-stable')"
      }
    }
    description = "OWASP: Block known vulnerability scanners"
  }

  # Protocol attack protection
  rule {
    action   = "deny(403)"
    priority = 1006
    preview  = true
    match {
      expr {
        expression = "evaluatePreconfiguredWaf('protocolattack-v33-stable')"
      }
    }
    description = "OWASP: Block protocol attacks (HTTP splitting, smuggling)"
  }

  # Session fixation protection
  rule {
    action   = "deny(403)"
    priority = 1007
    preview  = true
    match {
      expr {
        expression = "evaluatePreconfiguredWaf('sessionfixation-v33-stable')"
      }
    }
    description = "OWASP: Block session fixation attacks"
  }

  depends_on = [google_project_service.apis["compute.googleapis.com"]]
}

# -----------------------------------------------------------------------------
# Serverless Network Endpoint Group (NEG) for Cloud Run
# -----------------------------------------------------------------------------

resource "google_compute_region_network_endpoint_group" "n8n" {
  count = var.enable_waf ? 1 : 0

  project               = google_project.n8n.project_id
  name                  = "${var.app_name}-serverless-neg"
  network_endpoint_type = "SERVERLESS"
  region                = var.region

  cloud_run {
    service = google_cloud_run_v2_service.n8n.name
  }
}

# -----------------------------------------------------------------------------
# Backend service with Cloud Armor attached
# -----------------------------------------------------------------------------

resource "google_compute_backend_service" "n8n" {
  count = var.enable_waf ? 1 : 0

  project = google_project.n8n.project_id
  name    = "${var.app_name}-backend"

  protocol    = "HTTPS"
  timeout_sec = 600 # Match Cloud Run's 10-minute timeout

  security_policy = google_compute_security_policy.n8n[0].id

  backend {
    group = google_compute_region_network_endpoint_group.n8n[0].id
  }

  log_config {
    enable      = true
    sample_rate = 1.0 # Log all requests (reduce in high-traffic production)
  }
}

# -----------------------------------------------------------------------------
# URL map (routes HTTPS traffic to backend)
# -----------------------------------------------------------------------------

resource "google_compute_url_map" "n8n" {
  count = var.enable_waf ? 1 : 0

  project         = google_project.n8n.project_id
  name            = "${var.app_name}-url-map"
  default_service = google_compute_backend_service.n8n[0].id
}

# -----------------------------------------------------------------------------
# Managed SSL certificate (auto-provisioned by Google)
# -----------------------------------------------------------------------------
# NOTE: After terraform apply, you must point your domain's DNS to the LB IP.
# The certificate will only provision after DNS propagation (up to 60 min).
# Check status: gcloud compute ssl-certificates describe <name> --project <id>
# -----------------------------------------------------------------------------

resource "google_compute_managed_ssl_certificate" "n8n" {
  count = var.enable_waf ? 1 : 0

  project = google_project.n8n.project_id
  name    = "${var.app_name}-ssl-cert"

  managed {
    domains = [var.custom_domain]
  }

  lifecycle {
    precondition {
      condition     = var.custom_domain != ""
      error_message = "custom_domain must be set when enable_waf is true (required for SSL certificate)."
    }
  }
}

# -----------------------------------------------------------------------------
# HTTPS proxy + forwarding rule (port 443)
# -----------------------------------------------------------------------------

resource "google_compute_target_https_proxy" "n8n" {
  count = var.enable_waf ? 1 : 0

  project = google_project.n8n.project_id
  name    = "${var.app_name}-https-proxy"
  url_map = google_compute_url_map.n8n[0].id

  ssl_certificates = [google_compute_managed_ssl_certificate.n8n[0].id]
}

resource "google_compute_global_forwarding_rule" "https" {
  count = var.enable_waf ? 1 : 0

  project    = google_project.n8n.project_id
  name       = "${var.app_name}-https-rule"
  target     = google_compute_target_https_proxy.n8n[0].id
  ip_address = google_compute_global_address.n8n[0].id
  port_range = "443"

  labels = var.labels
}

# -----------------------------------------------------------------------------
# HTTP → HTTPS redirect (port 80 → 443)
# -----------------------------------------------------------------------------

resource "google_compute_url_map" "https_redirect" {
  count = var.enable_waf ? 1 : 0

  project = google_project.n8n.project_id
  name    = "${var.app_name}-http-redirect"

  default_url_redirect {
    https_redirect         = true
    redirect_response_code = "MOVED_PERMANENTLY_DEFAULT"
    strip_query            = false
  }
}

resource "google_compute_target_http_proxy" "redirect" {
  count = var.enable_waf ? 1 : 0

  project = google_project.n8n.project_id
  name    = "${var.app_name}-http-proxy"
  url_map = google_compute_url_map.https_redirect[0].id
}

resource "google_compute_global_forwarding_rule" "http_redirect" {
  count = var.enable_waf ? 1 : 0

  project    = google_project.n8n.project_id
  name       = "${var.app_name}-http-redirect-rule"
  target     = google_compute_target_http_proxy.redirect[0].id
  ip_address = google_compute_global_address.n8n[0].id
  port_range = "80"

  labels = var.labels
}
