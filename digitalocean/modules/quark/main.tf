# Release and NixOS OTA artifact hosting for the quark client
# (github.com/autobutler-org/quark) on DigitalOcean Spaces.
#
# A shared module has no backend, so unlike a root module (where the terraform block lives
# in backend.tf) this module's terraform block lives in main.tf. Constraints are floors,
# not pins; the root module in digitalocean/autobutler/ is where versions get pinned.
terraform {
  required_version = ">= 1.16"

  required_providers {
    digitalocean = {
      source  = "digitalocean/digitalocean"
      version = ">= 2.50"
    }
  }
}

locals {
  custom_domain_enabled = var.dns_zone_name != null && var.dns_record_name != null
  custom_domain         = local.custom_domain_enabled ? "${var.dns_record_name}.${var.dns_zone_name}" : null
  public_host           = local.custom_domain_enabled ? local.custom_domain : digitalocean_cdn.releases.endpoint
}
