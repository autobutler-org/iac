output "bucket_name" {
  description = "Name of the Spaces bucket serving Quark release artifacts."
  value       = digitalocean_spaces_bucket.releases.name
}

output "bucket_domain_name" {
  description = "Virtual-hosted domain name of the Spaces bucket."
  value       = digitalocean_spaces_bucket.releases.bucket_domain_name
}

output "endpoint" {
  description = "Regional S3 endpoint URL for the Spaces bucket."
  value       = "https://${digitalocean_spaces_bucket.releases.region}.digitaloceanspaces.com"
}

output "cdn_endpoint" {
  description = "Default DigitalOcean CDN endpoint hostname for the Quark release bucket."
  value       = digitalocean_cdn.releases.endpoint
}

output "cdn_custom_domain" {
  description = "Custom HTTPS hostname attached to the Spaces CDN endpoint, or null when unset."
  value       = local.custom_domain
}

output "release_base_url" {
  description = "Base HTTPS URL that Quark release artifacts are published under."
  value       = "https://${local.public_host}/quark"
}

output "ota_channel_base_url" {
  description = "Base HTTPS URL for the signed NixOS OTA binary cache and board manifests."
  value       = "https://${local.public_host}/nixos"
}

output "project_resource_urns" {
  description = "DigitalOcean Project-assignable resource URNs owned by this module."
  value = [
    digitalocean_spaces_bucket.releases.urn,
  ]
}
