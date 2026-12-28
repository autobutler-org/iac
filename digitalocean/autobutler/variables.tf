variable "region" {
  description = "Default DigitalOcean region slug for all resources. nyc3 supports Droplets, Managed PostgreSQL, and Volumes."
  type        = string
  default     = "nyc3"
}

variable "tags" {
  description = "Extra DigitalOcean tags appended to the defaults in main.tf (only letters, digits, colons, hyphens, and underscores)."
  type        = list(string)
  default     = []
}

variable "operator_ssh_public_key" {
  description = "SSH public key registered once with DigitalOcean and injected into every Droplet. Public half only."
  type        = string
  default     = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGw7GxV0P2qBJmwp/4qaCXnbKMZRhIkK+l38/8cSyfA3 admin@autobutler.org"
}

variable "dns_zone" {
  description = "Apex domain managed in DigitalOcean DNS (full autobutler.org zone)."
  type        = string
  default     = "autobutler.org"
}

variable "quark_headscale_domain" {
  description = "Public FQDN the quark tailnet's headscale control server is reached on."
  type        = string
  default     = "quark.ts.autobutler.org"
}

variable "quark_headscale_base_domain" {
  description = "MagicDNS base domain headscale hands out to nodes on the quark tailnet."
  type        = string
  default     = "headscale.quark.ts.autobutler.org"
}

variable "quark_headscale_admin_email" {
  description = "Email registered with Let's Encrypt for expiry notices on the quark headscale certificate."
  type        = string
  default     = "admin@autobutler.org"
}

variable "quark_push_relay_domain" {
  description = "Public FQDN every Quark sends its iPhone wake pings to (DefaultRelayURL in quark's internal/push)."
  type        = string
  default     = "quark.push.autobutler.org"
}

variable "quark_instance_version_url" {
  description = "Raw HTTPS URL of the pinned QUARK_VERSION file polled by quark-update.timer on the Droplet."
  type        = string
  default     = "https://raw.githubusercontent.com/autobutler-org/iac/main/digitalocean/autobutler/quark.version"
}
