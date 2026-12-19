output "quark_bucket_name" {
  description = "Name of the Spaces bucket serving Quark release artifacts."
  value       = module.quark.bucket_name
}

output "quark_bucket_domain_name" {
  description = "Virtual-hosted domain name of the Quark release Spaces bucket."
  value       = module.quark.bucket_domain_name
}

output "quark_spaces_endpoint" {
  description = "Regional S3 endpoint URL for the Quark release Spaces bucket."
  value       = module.quark.endpoint
}

output "quark_cdn_endpoint" {
  description = "Default DigitalOcean CDN endpoint hostname for the Quark release bucket."
  value       = module.quark.cdn_endpoint
}

output "quark_cdn_custom_domain" {
  description = "Custom HTTPS hostname attached to the Quark release Spaces CDN."
  value       = module.quark.cdn_custom_domain
}

output "quark_release_base_url" {
  description = "Base HTTPS URL that Quark release artifacts are published under."
  value       = module.quark.release_base_url
}

output "quark_ota_channel_base_url" {
  description = "Base HTTPS URL for the signed NixOS OTA binary cache and board manifests."
  value       = module.quark.ota_channel_base_url
}

output "quark_instance_url" {
  description = "Public HTTPS URL of the Quark instance."
  value       = module.quark_instance.url
}

output "quark_instance_public_ip" {
  description = "Static Reserved IPv4 address of the Quark instance Droplet."
  value       = module.quark_instance.public_ip_address
}

output "quark_instance_droplet_id" {
  description = "ID of the running Quark instance Droplet."
  value       = module.quark_instance.droplet_id
}

output "quark_instance_data_volume_name" {
  description = "Name of the persistent Block Storage volume attached to the Quark instance."
  value       = module.quark_instance.data_volume_name
}

output "quark_instance_postgres_cluster_id" {
  description = "ID of the Quark instance Managed PostgreSQL cluster."
  value       = module.quark_instance.postgres_cluster_id
}

output "quark_instance_postgres_private_host" {
  description = "Private VPC hostname of the Quark instance Managed PostgreSQL cluster."
  value       = module.quark_instance.postgres_private_host
}

output "quark_instance_postgres_port" {
  description = "Port of the Quark instance Managed PostgreSQL cluster."
  value       = module.quark_instance.postgres_port
}

output "quark_instance_postgres_database" {
  description = "Database name created for the Quark instance."
  value       = module.quark_instance.postgres_database
}

output "quark_instance_postgres_user" {
  description = "Database user used by the Quark instance."
  value       = module.quark_instance.postgres_user
}

output "quark_headscale_droplet_id" {
  description = "ID of the Quark Headscale Droplet."
  value       = module.quark_headscale.droplet_id
}

output "quark_headscale_droplet_name" {
  description = "Name of the Quark Headscale Droplet."
  value       = module.quark_headscale.droplet_name
}

output "quark_headscale_public_ip" {
  description = "Static Reserved IPv4 address of the Quark Headscale Droplet."
  value       = module.quark_headscale.public_ip_address
}

output "quark_headscale_data_volume_name" {
  description = "Name of the persistent Block Storage volume holding Headscale state and TLS certificates."
  value       = module.quark_headscale.data_volume_name
}

output "quark_headscale_dns_record_required" {
  description = "DNS A record required before certbot can issue a certificate for the Quark Headscale host."
  value       = module.quark_headscale.dns_record_required
}

output "dns_zone_name" {
  description = "Apex domain registered in DigitalOcean DNS for delegated ts, cloud, and releases records."
  value       = digitalocean_domain.autobutler.name
}

output "digitalocean_nameservers" {
  description = "Authoritative DigitalOcean nameservers to configure as NS records for delegated labels at Porkbun."
  value       = ["ns1.digitalocean.com", "ns2.digitalocean.com", "ns3.digitalocean.com"]
}
