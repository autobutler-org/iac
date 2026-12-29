# Droplet running Headscale, nginx, certbot, and the provisioning service.
#
# All persistent state (/var/lib/headscale including db.sqlite, noise_private.key, and
# provisioning-household.key, plus /etc/letsencrypt and the push relay's Apple key) lives on the prevent_destroy Block
# Storage volume, and the static IP lives on the prevent_destroy Reserved IP. Replacing
# this Droplet when var.headscale_version, var.provisioning_repo_ref or var.push_relay_repo_ref changes
# therefore preserves the entire tailnet safely.
#
# DigitalOcean offers x86_64 Droplets only (no ARM64). The default size is 2 GiB RAM
# (s-1vcpu-2gb-amd) so compiling the provisioning Go module on the host does not OOM.
resource "digitalocean_droplet" "this" {
  name       = local.name
  region     = var.region
  size       = var.droplet_size
  image      = "ubuntu-24-04-x64"
  vpc_uuid   = digitalocean_vpc.this.id
  ssh_keys   = var.ssh_key_fingerprints
  volume_ids = [digitalocean_volume.data.id]
  monitoring = true
  backups    = true
  tags       = var.tags
  user_data  = local.setup_script
}
