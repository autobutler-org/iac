output "droplet_id" {
  description = "ID of the Headscale Droplet."
  value       = digitalocean_droplet.this.id
}

output "droplet_name" {
  description = "Name of the Headscale Droplet."
  value       = digitalocean_droplet.this.name
}

output "public_ip_address" {
  description = "Static Reserved IPv4 address assigned to the Headscale Droplet."
  value       = digitalocean_reserved_ip.this.ip_address
}

output "data_volume_name" {
  description = "Name of the persistent Block Storage volume holding /var/lib/headscale and /etc/letsencrypt."
  value       = digitalocean_volume.data.name
}

output "dns_record_required" {
  description = "DNS A record required before certbot can issue a certificate for headscale_domain."
  value       = "${var.headscale_domain} A ${digitalocean_reserved_ip.this.ip_address}"
}

output "project_resource_urns" {
  description = "DigitalOcean Project-assignable resource URNs owned by this module."
  value = [
    digitalocean_droplet.this.urn,
    digitalocean_reserved_ip.this.urn,
    digitalocean_volume.data.urn,
  ]
}
