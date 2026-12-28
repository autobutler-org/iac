# Headscale control server for the quark tailnet on a DigitalOcean Droplet.
module "quark_headscale" {
  source = "../modules/headscale"

  name_prefix           = "quark-headscale"
  region                = var.region
  headscale_domain      = var.quark_headscale_domain
  headscale_base_domain = var.quark_headscale_base_domain
  admin_email           = var.quark_headscale_admin_email
  admin_username        = "quark"
  ssh_key_fingerprints  = [digitalocean_ssh_key.operator.fingerprint]

  # Tag in this repository; provisioning/ moved here from quark's cmd/provisioning/.
  provisioning_repo_ref = "provisioning-v1.0.0"

  # cmd/push-relay in autobutler-org/quark. Move the tag only when the relay itself changes,
  # because a new value replaces the Droplet.
  push_relay_domain   = var.quark_push_relay_domain
  push_relay_repo_ref = "v0.75.0"

  dns_zone_name = digitalocean_domain.autobutler.name
  tags          = local.tags
}
