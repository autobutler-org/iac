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

output "release_base_url" {
  description = "Base HTTPS URL that Quark release artifacts are published under."
  value       = "https://${digitalocean_spaces_bucket.releases.bucket_domain_name}/quark"
}

output "project_resource_urns" {
  description = "DigitalOcean Project-assignable resource URNs owned by this module."
  value = [
    digitalocean_spaces_bucket.releases.urn,
  ]
}
