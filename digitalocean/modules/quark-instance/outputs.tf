output "url" {
  description = "Public HTTPS URL of the Quark instance."
  value       = "https://${local.hostname}"
}

output "public_ip_address" {
  description = "Static Reserved IPv4 address assigned to the Quark instance Droplet."
  value       = digitalocean_reserved_ip.this.ip_address
}

output "droplet_id" {
  description = "ID of the running Quark instance Droplet."
  value       = digitalocean_droplet.this.id
}

output "data_volume_name" {
  description = "Name of the persistent Block Storage volume attached at /mnt/quark-data."
  value       = digitalocean_volume.data.name
}

output "postgres_cluster_id" {
  description = "ID of the Managed PostgreSQL cluster, or null when postgres_enabled is false."
  value       = var.postgres_enabled ? digitalocean_database_cluster.quark[0].id : null
}

output "postgres_private_host" {
  description = "Private VPC hostname of the Managed PostgreSQL cluster, or null when disabled."
  value       = var.postgres_enabled ? digitalocean_database_cluster.quark[0].private_host : null
}

output "postgres_port" {
  description = "Port of the Managed PostgreSQL cluster, or null when disabled."
  value       = var.postgres_enabled ? digitalocean_database_cluster.quark[0].port : null
}

output "postgres_database" {
  description = "Name of the Quark PostgreSQL database, or null when disabled."
  value       = var.postgres_enabled ? local.postgres_database : null
}

output "postgres_user" {
  description = "Name of the Quark PostgreSQL user, or null when disabled."
  value       = var.postgres_enabled ? digitalocean_database_cluster.quark[0].user : null
}

output "project_resource_urns" {
  description = "DigitalOcean Project-assignable resource URNs owned by this module."
  value = concat(
    [
      digitalocean_droplet.this.urn,
      digitalocean_reserved_ip.this.urn,
      digitalocean_volume.data.urn,
    ],
    var.postgres_enabled ? [digitalocean_database_cluster.quark[0].urn] : [],
  )
}
