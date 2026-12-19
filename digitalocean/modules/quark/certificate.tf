# DigitalOcean-managed Let's Encrypt certificate for the Spaces CDN custom subdomain.
# Requires DigitalOcean DNS to serve the delegated subdomain (and the API token to carry
# certificate scopes).
resource "digitalocean_certificate" "releases" {
  count = local.custom_domain_enabled ? 1 : 0

  name    = "${var.bucket_name}-cdn"
  type    = "lets_encrypt"
  domains = [local.custom_domain]

  lifecycle {
    create_before_destroy = true
  }
}
