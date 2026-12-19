# A public Quark server running behind Caddy on a DigitalOcean Droplet, with persistent
# data on a Block Storage volume and an optional Managed PostgreSQL 17 cluster in the
# same VPC.
#
# Bumping var.quark_version updates user_data and replaces the Droplet while leaving the
# prevent_destroy Block Storage volume, Reserved IP, and Managed PostgreSQL untouched.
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
  hostname          = "${var.dns_record_name}.${var.dns_zone_name}"
  postgres_database = "quark"
  postgres_user     = "quark"
  data_mount_path   = "/mnt/quark-data"
  env_file_path     = "${local.data_mount_path}/config/quark.env"

  setup_script = templatefile("${path.module}/templates/setup-quark.bash.tftpl", {
    hostname         = local.hostname
    admin_username   = var.admin_username
    volume_name      = digitalocean_volume.data.name
    data_mount_path  = local.data_mount_path
    env_file_path    = local.env_file_path
    quark_version    = var.quark_version
    database_backend = var.database_backend
  })
}
