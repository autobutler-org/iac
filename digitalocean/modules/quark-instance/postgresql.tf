# Managed PostgreSQL 17 cluster in the instance VPC.
#
# Unlike Azure Database for PostgreSQL flexible server, DigitalOcean Managed PostgreSQL
# 17 allows CREATE EXTENSION pg_trgm and CREATE EXTENSION unaccent without a separate
# server-parameter allow-list resource.
#
# Connection credentials are NOT placed in Droplet user_data or root outputs. Operators
# read the generated password for local.postgres_user from the DigitalOcean API or
# control panel and write QUARK_DATABASE_URL into /mnt/quark-data/config/quark.env.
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

resource "digitalocean_database_user" "quark" {
  count = var.postgres_enabled ? 1 : 0

  cluster_id = digitalocean_database_cluster.quark[0].id
  name       = local.postgres_user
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
