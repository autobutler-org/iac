# CNAME pointing the custom release hostname at the DigitalOcean Spaces CDN endpoint.
# DigitalOcean requires a trailing dot on FQDN CNAME targets.
resource "digitalocean_record" "cdn" {
  count = local.custom_domain_enabled ? 1 : 0

  domain = var.dns_zone_name
  type   = "CNAME"
  name   = var.dns_record_name
  value  = "${digitalocean_cdn.releases.endpoint}."
  ttl    = 300
}
