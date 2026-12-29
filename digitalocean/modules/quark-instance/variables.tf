variable "name" {
  description = "Name prefix for the Quark instance Droplet and supporting resources."
  type        = string
}

variable "region" {
  description = "DigitalOcean region slug for the VPC, Droplet, volume, Reserved IP, and PostgreSQL cluster."
  type        = string
  default     = "nyc3"
}

variable "vpc_ip_range" {
  description = "RFC1918 CIDR range for the Quark instance VPC."
  type        = string
  default     = "10.102.0.0/16"
}

variable "droplet_size" {
  description = "DigitalOcean Droplet size slug (x86_64 only). 2 GiB holds the two Quark versions that overlap during an update. AMD because nyc3 stopped offering s-1vcpu-2gb."
  type        = string
  default     = "s-1vcpu-2gb-amd"
}

variable "admin_username" {
  description = "Non-root sudo username provisioned by cloud-init with the operator SSH keys."
  type        = string
  default     = "quark"
}

variable "ssh_key_fingerprints" {
  description = "DigitalOcean SSH key IDs or fingerprints authorized on the Droplet."
  type        = list(string)
}

variable "allowed_ssh_cidrs" {
  description = "Source CIDR blocks permitted to reach TCP port 22."
  type        = list(string)
  default     = ["0.0.0.0/0", "::/0"]
}

variable "quark_version_url" {
  description = "Raw HTTPS URL of the pinned QUARK_VERSION=<semver> file polled by quark-update.timer for in-place container upgrades."
  type        = string
}

variable "quark_update_interval" {
  description = "Systemd timer interval (OnUnitActiveSec) for polling quark_version_url."
  type        = string
  default     = "1min"
}

variable "data_volume_size_gb" {
  description = "Size in GiB of the persistent Block Storage volume holding /var/lib/quark, Caddy state, and quark.env."
  type        = number
  default     = 100
}

variable "dns_zone_name" {
  description = "DigitalOcean DNS domain hosting the Quark instance A record."
  type        = string
}

variable "dns_record_name" {
  description = "Zone-relative hostname of the Quark instance A record."
  type        = string
  default     = "quark"
}

variable "postgres_enabled" {
  description = "Create the Managed PostgreSQL 17 cluster, database, and firewall."
  type        = bool
  default     = true
}

variable "database_backend" {
  description = "Database backend Quark uses: \"sqlite\" (on the data volume) or \"postgres\" (the Managed PostgreSQL cluster)."
  type        = string
  default     = "postgres"

  validation {
    condition     = contains(["sqlite", "postgres"], var.database_backend)
    error_message = "database_backend must be \"sqlite\" or \"postgres\"."
  }

  validation {
    condition     = var.database_backend != "postgres" || var.postgres_enabled
    error_message = "database_backend = \"postgres\" requires postgres_enabled = true."
  }
}

variable "postgres_cluster_name" {
  description = "Name of the Managed PostgreSQL cluster. Required when postgres_enabled is true."
  type        = string
  default     = null

  validation {
    condition     = !var.postgres_enabled || var.postgres_cluster_name != null
    error_message = "postgres_enabled = true requires postgres_cluster_name."
  }
}

variable "postgres_size" {
  description = "DigitalOcean Managed PostgreSQL node size slug."
  type        = string
  default     = "db-s-1vcpu-1gb"
}

variable "postgres_extra_allowed_ips" {
  description = "Additional IPv4 addresses permitted by the Managed PostgreSQL firewall (for temporary migrations or maintenance)."
  type        = set(string)
  default     = []

  validation {
    condition     = alltrue([for ip in var.postgres_extra_allowed_ips : can(cidrnetmask("${ip}/32"))])
    error_message = "postgres_extra_allowed_ips takes bare IPv4 addresses with no CIDR suffix."
  }
}

variable "tags" {
  description = "DigitalOcean tags applied to resources that support tagging (no slashes or dots)."
  type        = list(string)
  default     = []
}
