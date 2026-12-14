variable "name" {
  description = "Name of the container group."
  type        = string
}

variable "resource_group_name" {
  description = "Existing resource group to create the instance in. The caller owns its lifecycle."
  type        = string
}

variable "location" {
  description = "Azure region for every resource this module creates."
  type        = string
  default     = "eastus"
}

variable "quark_version" {
  description = "Tag of ghcr.io/autobutler-org/quark to run: bare semver, no leading v. Changing it replaces the container group; the data share is untouched."
  type        = string
}

variable "dns_name_label" {
  description = "DNS label for the public IP, giving <label>.<location>.azurecontainer.io. Must be unique within the region. Only the CNAME target; the instance is served on the hostname in dns_zone_name."
  type        = string
}

variable "dns_zone_name" {
  description = "Azure DNS zone the instance's hostname lives in. Caddy requests its certificate for <dns_record_name>.<dns_zone_name>."
  type        = string
}

variable "dns_zone_resource_group_name" {
  description = "Resource group holding dns_zone_name."
  type        = string
}

variable "dns_record_name" {
  description = "Zone-relative name of the instance's CNAME."
  type        = string
  default     = "quark"
}

variable "storage_account_name" {
  description = "Globally unique name of the storage account holding the data share."
  type        = string
}

variable "data_share_quota_gb" {
  description = "Size cap of the share mounted at /var/lib/quark. Standard shares bill for what is used, not the quota."
  type        = number
  default     = 100
}

variable "postgres_enabled" {
  description = "Create the PostgreSQL flexible server, its database and firewall rules, the Key Vault holding its URL, and the identity that reads it. Leaves the container group alone; database_backend is what moves quark onto it."
  type        = bool
  default     = false
}

variable "database_backend" {
  description = "What quark stores its database in: \"sqlite\", the file on the data share, or \"postgres\", the server postgres_enabled creates. Move the data before switching; see the module README."
  type        = string
  default     = "sqlite"

  validation {
    condition     = contains(["sqlite", "postgres"], var.database_backend)
    error_message = "database_backend must be \"sqlite\" or \"postgres\"."
  }

  validation {
    condition     = var.database_backend != "postgres" || var.postgres_enabled
    error_message = "database_backend = \"postgres\" needs postgres_enabled = true: there is no server to connect to without it."
  }
}

variable "postgres_server_name" {
  description = "Globally unique name of the PostgreSQL flexible server. Required when postgres_enabled is true."
  type        = string
  default     = null

  validation {
    condition     = !var.postgres_enabled || var.postgres_server_name != null
    error_message = "postgres_enabled = true needs a postgres_server_name."
  }
}

variable "postgres_location" {
  description = "Azure region for the PostgreSQL flexible server. Separate from location because flexible server capacity in a region is granted per subscription, and has been refused here before (#124)."
  type        = string
  default     = "eastus"
}

variable "postgres_extra_allowed_ips" {
  description = "IPv4 addresses the PostgreSQL firewall admits besides Azure services, one rule each. For a person's temporary access, such as the move from SQLite; keep it empty in main."
  type        = set(string)
  default     = []

  validation {
    condition     = alltrue([for ip in var.postgres_extra_allowed_ips : can(cidrnetmask("${ip}/32"))])
    error_message = "postgres_extra_allowed_ips takes bare IPv4 addresses, such as 203.0.113.7: no CIDR suffix."
  }
}

variable "key_vault_name" {
  description = "Globally unique name of the Key Vault holding the database URL, 3 to 24 characters. Required when postgres_enabled is true."
  type        = string
  default     = null

  validation {
    condition     = !var.postgres_enabled || var.key_vault_name != null
    error_message = "postgres_enabled = true needs a key_vault_name."
  }
}

variable "cpu" {
  description = "vCPUs for the quark container."
  type        = number
  default     = 1
}

variable "memory_gb" {
  description = "Memory in GB for the quark container."
  type        = number
  default     = 2
}

variable "tags" {
  description = "Tags applied to every resource this module manages."
  type        = map(string)
  default     = {}
}
