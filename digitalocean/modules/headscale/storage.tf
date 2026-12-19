# Persistent Block Storage volume bind-mounted at /var/lib/headscale (db.sqlite,
# noise_private.key, provisioning-household.key) and /etc/letsencrypt. Keeping state off
# the OS disk means upgrading headscale_version or provisioning_repo_ref via Droplet
# replacement preserves the entire tailnet and TLS certificates.
resource "digitalocean_volume" "data" {
  name                     = "${local.name}-data"
  region                   = var.region
  size                     = var.data_volume_size_gb
  initial_filesystem_type  = "ext4"
  initial_filesystem_label = "headscaledata"
  description              = "Persistent Headscale SQLite database, household key, and TLS certificates."
  tags                     = var.tags

  lifecycle {
    prevent_destroy = true
  }
}
