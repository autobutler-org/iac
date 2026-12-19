# Managed PostgreSQL 17 cluster in the instance VPC.
#
# Unlike Azure Database for PostgreSQL flexible server, DigitalOcean Managed PostgreSQL
# 17 allows CREATE EXTENSION pg_trgm and CREATE EXTENSION unaccent without a separate
# server-parameter allow-list resource.
#
# Quark connects as the cluster's doadmin user (digitalocean_database_cluster.quark[0].user),
# which owns the quark database and can run PostgreSQL 17 schema migrations (CREATE TABLE,
# CREATE EXTENSION) without manual GRANTs. Cloud-init writes /mnt/quark-data/config/quark.env
# automatically on boot; interpolating the sensitive cluster password marks
# digitalocean_droplet.this.user_data sensitive so Terraform masks it in plan output.
resource "digitalocean_database_cluster" "quark" {
  count = var.postgres_enabled ? 1 : 0

  name                 = var.postgres_cluster_name
  engine               = "pg"
  version              = "17"
  size                 = var.postgres_size
  region               = var.region
  node_count           = 1
  private_network_uuid = digitalocean_vpc.this.id
  tags                 = var.tags

  maintenance_window {
    day  = "sunday"
    hour = "06:00:00"
  }

  lifecycle {
    prevent_destroy = true
  }
}

resource "digitalocean_database_db" "quark" {
  count = var.postgres_enabled ? 1 : 0

  cluster_id = digitalocean_database_cluster.quark[0].id
  name       = local.postgres_database

  lifecycle {
    prevent_destroy = true
  }
}

# Only this Droplet (plus any temporary operator IPs) may reach the database cluster.
resource "digitalocean_database_firewall" "quark" {
  count = var.postgres_enabled ? 1 : 0

  cluster_id = digitalocean_database_cluster.quark[0].id

  rule {
    type  = "droplet"
    value = digitalocean_droplet.this.id
  }

  dynamic "rule" {
    for_each = var.postgres_extra_allowed_ips

    content {
      type  = "ip_addr"
      value = rule.value
    }
  }
}
