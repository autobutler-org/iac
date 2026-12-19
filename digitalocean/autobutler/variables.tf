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
  default     = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBFF2mZiRit7xR865+/Relyro1JBD1TzGT48XeC4XGSg autobutler.org@gmail.com"
}

variable "dns_zone" {
  description = "Apex domain registered in DigitalOcean DNS. Only delegated labels (ts, cloud) point at DigitalOcean's nameservers from Porkbun."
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

variable "quark_instance_version" {
  description = "Tag of ghcr.io/autobutler-org/quark the public quark instance runs, bare semver. Renovate bumps it; see quark-instance.tf."
  type        = string
  # renovate: datasource=docker depName=ghcr.io/autobutler-org/quark
  default = "0.70.0"
}
