# Cloudflare objects that were created by hand before they were codified.
# Terraform adopts them instead of creating duplicates (no downtime).
import {
  to = cloudflare_dns_record.web
  id = "${var.cloudflare_zone_id}/e64588f06757251a9de4c16d95966f1a"
}

import {
  to = cloudflare_dns_record.monitoring
  id = "${var.cloudflare_zone_id}/b1ff44bf0f3f3c6b5270dbf973a21c7f"
}

import {
  to = cloudflare_zone_setting.ssl
  id = "${var.cloudflare_zone_id}/ssl"
}

import {
  to = cloudflare_zero_trust_tunnel_cloudflared.monitoring
  id = "${var.cloudflare_account_id}/a338a235-b4d0-4640-9b2e-8ac73bb835ce"
}

import {
  to = cloudflare_zero_trust_tunnel_cloudflared_config.monitoring
  id = "${var.cloudflare_account_id}/a338a235-b4d0-4640-9b2e-8ac73bb835ce"
}
