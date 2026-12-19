# Spaces CDN endpoint in front of the release bucket. Keeping ttl low (60s) prevents
# stale NixOS OTA latest.json / latest.json.sig mismatches across releases.
resource "digitalocean_cdn" "releases" {
  origin           = digitalocean_spaces_bucket.releases.bucket_domain_name
  ttl              = var.cdn_ttl
  custom_domain    = local.custom_domain
  certificate_name = local.custom_domain_enabled ? digitalocean_certificate.releases[0].name : null
}
