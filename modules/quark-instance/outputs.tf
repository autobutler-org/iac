output "url" {
  description = "Public HTTPS URL of the quark instance."
  value       = "https://${local.hostname}"
}

output "storage_account_name" {
  description = "Storage account holding the data share."
  value       = azurerm_storage_account.data.name
}

output "data_share_name" {
  description = "Azure Files share mounted at /var/lib/quark. Mount it on another container group to move the instance."
  value       = azurerm_storage_share.quark.name
}

output "postgres_fqdn" {
  description = "Hostname of the PostgreSQL flexible server. TLS is required. Null while postgres_enabled is off."
  value       = one(azurerm_postgresql_flexible_server.quark[*].fqdn)
}

output "key_vault_name" {
  description = "Key Vault holding the database URL. Null while postgres_enabled is off."
  value       = one(azurerm_key_vault.quark[*].name)
}

output "database_url_secret_name" {
  description = "Name of the secret in key_vault_name holding quark's whole PostgreSQL URL, password included. Null while postgres_enabled is off."
  value       = var.postgres_enabled ? local.database_url_secret_name : null
}
