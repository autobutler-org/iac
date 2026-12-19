variable "location" {
  description = "Default Azure region for resources in this subscription."
  type        = string
  default     = "eastus"
}

variable "tags" {
  description = "Extra tags merged over the defaults in main.tf and applied to everything here."
  type        = map(string)
  default     = {}
}

variable "cloud_dns_zone" {
  description = "Public DNS zone delegated to Azure for internet-facing services. Its parent stays at Porkbun; only this label is delegated."
  type        = string
  default     = "cloud.autobutler.org"
}

# No `# renovate:` comment, unlike digitalocean/autobutler/quark.version. The
# setup script verifies the download against goatcounter_sha256, which Renovate cannot
# update, so a version-only bump would merge, apply, and then fail on the VM. Bump both by
# hand; the module README says how to get the checksum.
variable "goatcounter_version" {
  description = "GoatCounter release tag the stats server runs. Move goatcounter_sha256 with it; see goatcounter.tf."
  type        = string
  default     = "v2.7.0"
}

variable "goatcounter_sha256" {
  description = "SHA-256 of goatcounter-<goatcounter_version>-linux-arm64.gz from the GoatCounter release page. GoatCounter publishes no checksum file, so this was computed from the downloaded asset when the version was pinned."
  type        = string
  default     = "ff5b2670b858bbe48802dfdc74130b6dcde2de9f5c1229b838eb9132769307dd"
}

variable "goatcounter_admin_email" {
  description = "Login email of the GoatCounter admin user. Its password is generated on the VM, never in terraform."
  type        = string
  default     = "admin@autobutler.org"
}

variable "goatcounter_ssh_public_key" {
  description = "SSH public key authorized on the GoatCounter VM. Public half only."
  type        = string
  default     = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBFF2mZiRit7xR865+/Relyro1JBD1TzGT48XeC4XGSg autobutler.org@gmail.com"
}
