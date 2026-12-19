# A public quark server running behind Caddy on a DigitalOcean Droplet, backed by a
# persistent Block Storage volume and Managed PostgreSQL 17.
module "quark_instance" {
  source = "../modules/quark-instance"

  name                  = "quark-instance"
  region                = var.region
  quark_version_url     = var.quark_instance_version_url
  ssh_key_fingerprints  = [digitalocean_ssh_key.operator.fingerprint]
  postgres_enabled      = true
  database_backend      = "postgres"
  postgres_cluster_name = "psql-autobutler-quark"
  dns_zone_name         = digitalocean_domain.autobutler.name
  dns_record_name       = "quark.cloud"
  tags                  = local.tags
}
