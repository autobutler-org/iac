variable "name_prefix" {
  description = "Prefix for every resource this module creates. The Droplet takes this name verbatim; supporting resources append suffixes."
  type        = string
}

variable "region" {
  description = "DigitalOcean region slug for the VPC, Droplet, volume, and Reserved IP."
  type        = string
  default     = "nyc3"
}

variable "vpc_ip_range" {
  description = "RFC1918 CIDR range for the headscale VPC."
  type        = string
  default     = "10.100.0.0/16"
}

variable "droplet_size" {
  description = "DigitalOcean Droplet size slug (x86_64 only). Defaults to 2 GiB so compiling provisioning/ does not OOM, on AMD because nyc3 stopped offering s-1vcpu-2gb."
  type        = string
  default     = "s-1vcpu-2gb-amd"
}

variable "vm_architecture" {
  description = "CPU architecture of the Droplet. DigitalOcean Droplets are x86_64 only, so this must be \"amd64\"."
  type        = string
  default     = "amd64"

  validation {
    condition     = var.vm_architecture == "amd64"
    error_message = "DigitalOcean Droplets only support \"amd64\"."
  }
}

variable "data_volume_size_gb" {
  description = "Size in GiB of the persistent Block Storage volume holding /var/lib/headscale and /etc/letsencrypt."
  type        = number
  default     = 10
}

variable "headscale_domain" {
  description = "Public FQDN clients reach headscale on, e.g. quark.ts.autobutler.org."
  type        = string
}

variable "headscale_base_domain" {
  description = "MagicDNS base domain headscale hands out to nodes on the tailnet. Must differ from headscale_domain."
  type        = string
  default     = "headscale.example.org"
}

variable "admin_email" {
  description = "Email registered with Let's Encrypt for expiry notices on the certbot certificate."
  type        = string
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

variable "headscale_version" {
  description = "Headscale release tag to install, e.g. v0.29.4. Move one minor version at a time."
  type        = string
  default     = "v0.29.4"
}

variable "go_version" {
  description = "Go toolchain version installed on the Droplet to build the provisioning binary."
  type        = string
  default     = "1.26.6"
}

variable "provisioning_repo_url" {
  description = "Git repository cloned on the Droplet to build the provisioning service."
  type        = string
  default     = "https://github.com/autobutler-org/iac.git"
}

variable "provisioning_repo_ref" {
  description = "Tag (or branch) of provisioning_repo_url to build, passed to git clone --branch."
  type        = string
  default     = "provisioning-v1.0.0"
}

variable "provisioning_package" {
  description = "Directory within provisioning_repo_url holding the provisioning service Go module."
  type        = string
  default     = "provisioning"
}

variable "provisioning_service_name" {
  description = "Name of the systemd unit and of the binary installed into /usr/local/bin."
  type        = string
  default     = "quark-provisioning"
}

variable "provisioning_source_dir" {
  description = "Directory on the Droplet the provisioning repository is cloned into."
  type        = string
  default     = "/opt/quark-src"
}

variable "provisioning_config_dir" {
  description = "Directory on the Droplet holding provisioning.env."
  type        = string
  default     = "/etc/quark"
}

variable "push_relay_domain" {
  description = "Public FQDN of Quark's iPhone push relay, e.g. quark.push.autobutler.org."
  type        = string
}

variable "push_relay_repo_ref" {
  description = "Tag of autobutler-org/quark to build cmd/push-relay from."
  type        = string
}

variable "dns_zone_name" {
  description = "DigitalOcean DNS domain to create the headscale A record in. Leave null to manage DNS externally."
  type        = string
  default     = null
}

variable "tags" {
  description = "DigitalOcean tags applied to resources that support tagging (no slashes or dots)."
  type        = list(string)
  default     = []
}
