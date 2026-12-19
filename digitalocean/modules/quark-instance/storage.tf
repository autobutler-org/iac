# Persistent Block Storage volume holding /var/lib/quark, Caddy's ACME state, and the
# operator-seeded /mnt/quark-data/config/quark.env file. Keeping all state off the
# Droplet OS disk lets version bumps replace the Droplet cleanly with zero data loss.
resource "digitalocean_volume" "data" {
  name                     = "${var.name}-data"
  region                   = var.region
  size                     = var.data_volume_size_gb
  initial_filesystem_type  = "ext4"
  initial_filesystem_label = "quarkdata"
  description              = "Persistent /var/lib/quark data, Caddy TLS state, and quark.env."
  tags                     = var.tags

  lifecycle {
    prevent_destroy = true
  }
}
