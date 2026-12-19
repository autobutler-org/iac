# A public Quark server running behind Caddy on a DigitalOcean Droplet, with persistent
# data on a Block Storage volume and an optional Managed PostgreSQL 17 cluster in the
# same VPC.
#
# Quark version bumps are rolled out in place by quark-update.timer without replacing the
# Droplet; only infrastructure or cloud-init changes replace the Droplet while leaving the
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
  data_mount_path   = "/mnt/quark-data"
  env_file_path     = "${local.data_mount_path}/config/quark.env"
  version_file_path = "${local.data_mount_path}/config/quark.version"

  # DigitalOcean Managed PostgreSQL defaults synchronous_commit = off on single-node
  # clusters, which Quark's startup durability check refuses.
  database_url = var.database_backend == "postgres" ? format(
    "postgres://%s:%s@%s:%d/%s?sslmode=require&options=-c%%20synchronous_commit%%3Don",
    digitalocean_database_cluster.quark[0].user,
    urlencode(digitalocean_database_cluster.quark[0].password),
    digitalocean_database_cluster.quark[0].private_host,
    digitalocean_database_cluster.quark[0].port,
    digitalocean_database_db.quark[0].name,
  ) : ""

  setup_script = templatefile("${path.module}/templates/setup-quark.bash.tftpl", {
    hostname              = local.hostname
    admin_username        = var.admin_username
    volume_name           = digitalocean_volume.data.name
    data_mount_path       = local.data_mount_path
    env_file_path         = local.env_file_path
    version_file_path     = local.version_file_path
    quark_version_url     = var.quark_version_url
    quark_update_interval = var.quark_update_interval
    database_backend      = var.database_backend
    database_url          = local.database_url
  })
}
