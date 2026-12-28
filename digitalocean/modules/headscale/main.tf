# A headscale control server on a DigitalOcean Droplet: nginx terminating TLS in front of
# headscale on loopback, plus the provisioning service built from provisioning/ in this
# repository and Quark's iPhone push relay built from a quark tag.
#
# All persistent state (/var/lib/headscale and /etc/letsencrypt) lives on a separate
# prevent_destroy Block Storage volume, and the public IP is a prevent_destroy Reserved IP.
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
  name            = var.name_prefix
  data_mount_path = "/mnt/headscale-data"

  setup_script = templatefile("${path.module}/templates/setup-headscale.bash.tftpl", {
    domain               = var.headscale_domain
    base_domain          = var.headscale_base_domain
    admin_email          = var.admin_email
    admin_username       = var.admin_username
    volume_name          = digitalocean_volume.data.name
    data_mount_path      = local.data_mount_path
    arch                 = var.vm_architecture
    go_version           = var.go_version
    headscale_version    = var.headscale_version
    repo_url             = var.provisioning_repo_url
    repo_ref             = var.provisioning_repo_ref
    provisioning_package = var.provisioning_package
    service_name         = var.provisioning_service_name
    source_dir           = var.provisioning_source_dir
    config_dir           = var.provisioning_config_dir
    push_domain          = var.push_relay_domain
    push_repo_ref        = var.push_relay_repo_ref
  })
}
