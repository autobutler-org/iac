# Spaces CDN endpoint in front of the release bucket. Keeping ttl low (60s) prevents
# stale NixOS OTA latest.json / latest.json.sig mismatches across releases.
# DigitalOcean automatically creates and manages the CNAME record in DigitalOcean DNS
# when custom_domain is set, so no separate digitalocean_record resource is declared.
resource "digitalocean_cdn" "releases" {
  origin           = digitalocean_spaces_bucket.releases.bucket_domain_name
  ttl              = var.cdn_ttl
  custom_domain    = local.custom_domain
  certificate_name = local.custom_domain_enabled ? digitalocean_certificate.releases[0].name : null
}
