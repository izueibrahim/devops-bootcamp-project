# Bonus: full IaC coverage. Everything on the Cloudflare side is managed here too:
# DNS for the app and the docs, the zone SSL mode, and the monitoring tunnel.
# These were first created by hand in the dashboard and then imported (imports.tf).

variable "cloudflare_account_id" {
  type    = string
  default = "b100cff9f08ae8ef744f96f636e7cdce"
}

variable "cloudflare_zone_id" {
  description = "Zone id of izueibrahim.my"
  type        = string
  default     = "ad2e90fa6a2acd8e86626527a39f1be5"
}

variable "domain" {
  type    = string
  default = "izueibrahim.my"
}

# ---------- web.<domain> -> Elastic IP (proxied, SSL Flexible) ----------
resource "cloudflare_dns_record" "web" {
  zone_id = var.cloudflare_zone_id
  name    = "web.${var.domain}"
  type    = "A"
  content = aws_eip.web.public_ip
  proxied = true
  ttl     = 1 # automatic
}

resource "cloudflare_zone_setting" "ssl" {
  zone_id    = var.cloudflare_zone_id
  setting_id = "ssl"
  value      = "flexible" # HTTPS visitor->Cloudflare, HTTP Cloudflare->origin:80
}

# ---------- monitoring.<domain> -> Cloudflare Tunnel -> grafana:3000 ----------
resource "cloudflare_zero_trust_tunnel_cloudflared" "monitoring" {
  account_id = var.cloudflare_account_id
  name       = "devops-monitoring"
  config_src = "cloudflare" # ingress rules live in Cloudflare, set below
}

resource "cloudflare_zero_trust_tunnel_cloudflared_config" "monitoring" {
  account_id = var.cloudflare_account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.monitoring.id
  config = {
    ingress = [
      {
        hostname = "monitoring.${var.domain}"
        service  = "http://grafana:3000" # compose service name on the monitoring server
      },
      { service = "http_status:404" }, # catch-all
    ]
  }
}

resource "cloudflare_dns_record" "monitoring" {
  zone_id = var.cloudflare_zone_id
  name    = "monitoring.${var.domain}"
  type    = "CNAME"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.monitoring.id}.cfargotunnel.com"
  proxied = true
  ttl     = 1
}

data "cloudflare_zero_trust_tunnel_cloudflared_token" "monitoring" {
  account_id = var.cloudflare_account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.monitoring.id
}

# ---------- docs.<domain> -> GitHub Pages (bonus: custom domain) ----------
# DNS only (not proxied) so GitHub can issue the HTTPS certificate itself.
resource "cloudflare_dns_record" "docs" {
  zone_id = var.cloudflare_zone_id
  name    = "docs.${var.domain}"
  type    = "CNAME"
  content = "izueibrahim.github.io"
  proxied = false
  ttl     = 1
}
