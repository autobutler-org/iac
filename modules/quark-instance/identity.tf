# What the container group reads the database URL with. User-assigned rather than the
# group's system-assigned identity: the group is replaced on every version bump, and a
# system identity would be a new principal each time, needing a new access policy before
# it could start.
resource "azurerm_user_assigned_identity" "quark" {
  count = var.postgres_enabled ? 1 : 0

  name                = local.identity_name
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = var.tags
}
