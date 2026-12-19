# Stateless compute host running Quark and Caddy in Docker containers.
#
# No lifecycle.prevent_destroy here by design: Quark version bumps happen in place via
# quark-update.timer without replacing the Droplet, while cloud-init or infra changes
# replace the Droplet and keep the Block Storage volume, Reserved IP, and Managed
# PostgreSQL cluster intact. Because volume_ids is set inline, the volume is attached
# before cloud-init runs.
resource "digitalocean_droplet" "this" {
  name       = var.name
  region     = var.region
  size       = var.droplet_size
  image      = "ubuntu-24-04-x64"
  vpc_uuid   = digitalocean_vpc.this.id
  ssh_keys   = var.ssh_key_fingerprints
  volume_ids = [digitalocean_volume.data.id]
  monitoring = true
  tags       = var.tags
  user_data  = local.setup_script

  # Wait until the previous Droplet releases the Block Storage volume before attaching
  # it to the replacement, avoiding "volume is already attached" errors on version bumps.
  # Terraform's default destroy-then-create already enforces that order.
}
