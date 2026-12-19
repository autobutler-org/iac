# Release and NixOS OTA artifact hosting for the quark client on DigitalOcean Spaces.
# Kept alongside Azure's quarkrelease account so GoReleaser and NixOS OTA workflows can
# dual-publish while devices transition.
module "quark" {
  source = "../modules/quark"

  bucket_name     = "autobutler-quark-releases"
  region          = var.region
  dns_zone_name   = digitalocean_domain.autobutler.name
  dns_record_name = "quark.releases"
}
