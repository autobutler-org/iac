# Holds the one secret quark needs, its whole database URL, password included. Quark reads
# the URL only from QUARK_DATABASE_URL, and an ACI environment variable, secure or not,
# lands in state. So the URL lives here, and the container group fetches it at start with
# its managed identity; see container.tf.
#
# Access policies, not Azure RBAC, for the reason in modules/ci-cluster/key_vault.tf: CI
# applies as a Contributor, which can write access policies but cannot create Key Vault
# data-plane role assignments. Policies added by hand, such as the one a person gives
# themselves to read the URL for the move, are left alone: the vault declares none inline.
resource "azurerm_key_vault" "quark" {
  count = var.postgres_enabled ? 1 : 0

  name                = var.key_vault_name
  resource_group_name = var.resource_group_name
  location            = var.location
  tenant_id           = data.azurerm_client_config.current[0].tenant_id
  sku_name            = "standard"

  rbac_authorization_enabled = false
  soft_delete_retention_days = 7
  purge_protection_enabled   = false

  tags = var.tags

  # The URL holds the only copy of the admin password outside the server.
  lifecycle {
    prevent_destroy = true
  }
}

# The apply identity writes the URL. It reads secrets back only because the provider reads
# a secret's metadata after writing it.
resource "azurerm_key_vault_access_policy" "github_actions" {
  count = var.postgres_enabled ? 1 : 0

  key_vault_id = azurerm_key_vault.quark[0].id
  tenant_id    = data.azurerm_client_config.current[0].tenant_id
  object_id    = data.azuread_service_principal.github_actions[0].object_id

  secret_permissions = [
    "Get",
    "List",
    "Set",
    "Delete",
    "Recover",
  ]
}

# Get only: the db-url container reads one secret by name.
resource "azurerm_key_vault_access_policy" "instance" {
  count = var.postgres_enabled ? 1 : 0

  key_vault_id = azurerm_key_vault.quark[0].id
  tenant_id    = data.azurerm_client_config.current[0].tenant_id
  object_id    = azurerm_user_assigned_identity.quark[0].principal_id

  secret_permissions = [
    "Get",
  ]
}

# Composed from the ephemeral password, which is allowed because value_wo is write-only:
# the string is sent to Azure and kept nowhere by terraform. The FQDN is derived from the
# server name, so it does not change underneath this; if the server is ever renamed, bump
# local.postgres_password_version so the new URL is written.
resource "azurerm_key_vault_secret" "database_url" {
  count = var.postgres_enabled ? 1 : 0

  name             = local.database_url_secret_name
  key_vault_id     = azurerm_key_vault.quark[0].id
  value_wo         = "postgres://${local.postgres_admin_login}:${ephemeral.random_password.postgres_admin[0].result}@${azurerm_postgresql_flexible_server.quark[0].fqdn}:5432/${local.postgres_database}?sslmode=require"
  value_wo_version = local.postgres_password_version
  content_type     = "QUARK_DATABASE_URL for ${local.postgres_admin_login} on ${azurerm_postgresql_flexible_server.quark[0].fqdn}"

  depends_on = [azurerm_key_vault_access_policy.github_actions]

  lifecycle {
    prevent_destroy = true
  }
}
