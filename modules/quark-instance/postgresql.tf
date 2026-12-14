# Quark's database, off the data share. SQLite on Azure Files corrupted twice; see the
# module README, "Known limitation: SQLite on Azure Files". Files stay on the share: only
# the database moves.
#
# Behind var.postgres_enabled because Azure has refused flexible server creation in this
# subscription before (#124). The location is its own variable so a fallback region is a
# one-line change in the caller.
#
# One burstable server, one database. No HA, no geo-redundant backup: 7 days of
# point-in-time restore is the recovery story, as it is for the factory server.
#
# The admin password is generated during the apply and written to two write-only
# arguments, here and in the vault (as part of the URL). It is in no variable, plan or
# state. Bump local.postgres_password_version to rotate it.
ephemeral "random_password" "postgres_admin" {
  count = var.postgres_enabled ? 1 : 0

  length = 40
  # Alphanumeric only: the password is embedded in a URL, and quark parses that URL as
  # given, so a reserved character would need escaping nobody wants to get wrong.
  special = false
}

resource "azurerm_postgresql_flexible_server" "quark" {
  count = var.postgres_enabled ? 1 : 0

  name                = var.postgres_server_name
  resource_group_name = var.resource_group_name
  location            = var.postgres_location
  version             = "17"
  sku_name            = "B_Standard_B1ms"
  storage_mb          = 32768

  administrator_login               = local.postgres_admin_login
  administrator_password_wo         = ephemeral.random_password.postgres_admin[0].result
  administrator_password_wo_version = local.postgres_password_version
  public_network_access_enabled     = true
  backup_retention_days             = 7
  geo_redundant_backup_enabled      = false
  auto_grow_enabled                 = true

  tags = var.tags

  lifecycle {
    prevent_destroy = true
    # Azure picks a zone on create. Pinning one that the region does not offer this
    # SKU in fails the create.
    ignore_changes = [zone]
  }
}

resource "azurerm_postgresql_flexible_server_database" "quark" {
  count = var.postgres_enabled ? 1 : 0

  name      = local.postgres_database
  server_id = azurerm_postgresql_flexible_server.quark[0].id
  charset   = "UTF8"
  collation = "en_US.utf8"

  lifecycle {
    prevent_destroy = true
  }
}

# Quark's migrations create unaccent (066_music_search) and pg_trgm (067_file_index_trgm).
# Azure Database for PostgreSQL flexible server refuses CREATE EXTENSION for both unless
# they are allow-listed here.
resource "azurerm_postgresql_flexible_server_configuration" "extensions" {
  count = var.postgres_enabled ? 1 : 0

  name      = "azure.extensions"
  server_id = azurerm_postgresql_flexible_server.quark[0].id
  value     = "PG_TRGM,UNACCENT"
}

# The container group's public IP changes on every replacement, and every version bump is
# a replacement, so it cannot be pinned here. 0.0.0.0 to 0.0.0.0 is Azure's "allow public
# access from any Azure service" rule: it admits any address inside Azure, other tenants'
# included. What still stands between them and the data is TLS (required by the server's
# default) and a 40-character password that exists only in the server and the vault.
#
# The alternative, VNet injection for both, would take away the container group's public
# IP, and Caddy needs that to serve the instance and answer the ACME challenge.
resource "azurerm_postgresql_flexible_server_firewall_rule" "azure_services" {
  count = var.postgres_enabled ? 1 : 0

  name             = "allow-azure-services"
  server_id        = azurerm_postgresql_flexible_server.quark[0].id
  start_ip_address = "0.0.0.0"
  end_ip_address   = "0.0.0.0"
}

# Temporary holes for a person, such as the operator's address during the one-time move
# from SQLite. Meant to be empty in main; see the module README.
resource "azurerm_postgresql_flexible_server_firewall_rule" "extra" {
  for_each = var.postgres_enabled ? var.postgres_extra_allowed_ips : toset([])

  name             = "extra-${replace(each.key, ".", "-")}"
  server_id        = azurerm_postgresql_flexible_server.quark[0].id
  start_ip_address = each.key
  end_ip_address   = each.key
}
