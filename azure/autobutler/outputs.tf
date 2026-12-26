output "quark_resource_group_name" {
  description = "Resource group holding the quark release storage account."
  value       = module.quark.resource_group_name
}

output "quark_storage_account_name" {
  description = "Name of the storage account serving quark release artifacts."
  value       = module.quark.storage_account_name
}

output "quark_container_name" {
  description = "Blob container serving quark release artifacts."
  value       = module.quark.container_name
}

output "quark_blob_endpoint" {
  description = "Blob service endpoint the quark client passes to azblob.NewClientWithNoCredential."
  value       = module.quark.blob_endpoint
}

output "quark_release_base_url" {
  description = "Base URL that quark release artifacts are published under, matching UpdateSource.UpdateUrl() in the quark client."
  value       = module.quark.release_base_url
}

output "cloud_dns_zone_nameservers" {
  description = "NS records to create for the cloud label at Porkbun. One-time step; until they exist nothing under the zone resolves."
  value       = azurerm_dns_zone.cloud.name_servers
}

output "goatcounter_url" {
  description = "GoatCounter dashboard. Log in with goatcounter_admin_email and the password generated on the VM; see modules/goatcounter/README.md."
  value       = module.goatcounter.url
}

output "goatcounter_count_url" {
  description = "Endpoint autobutler.org and quark.autobutler.org send their page view beacon to."
  value       = module.goatcounter.count_url
}

output "goatcounter_vm_name" {
  description = "Name of the GoatCounter VM, for az ssh vm --resource-group goatcounter --name <this>."
  value       = module.goatcounter.vm_name
}

output "goatcounter_backup_container_url" {
  description = "Blob container holding the daily GoatCounter database backups."
  value       = module.goatcounter.backup_container_url
}
