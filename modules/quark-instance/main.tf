# A shared module has no backend, so unlike a root module (where the terraform block lives
# in backend.tf) this module's terraform block lives in main.tf. That also gives the module
# the main.tf entrypoint `terraform_standard_module_structure` expects, without splitting
# the resources out of the per-type file they belong in.
#
# The constraints are floors, not pins. A module should not over-constrain its callers; the
# root module in azure/<subscription>/ is where versions actually get pinned.
terraform {
  required_version = ">= 1.16"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 5.0"
    }
    # Looks up the apply identity for the vault's access policy. See key_vault.tf.
    azuread = {
      source  = "hashicorp/azuread"
      version = ">= 3.0"
    }
    # Ephemeral random_password: the PostgreSQL admin password is generated during the
    # apply and written only to write-only arguments, so it is never in state or a plan.
    random = {
      source  = "hashicorp/random"
      version = ">= 3.7"
    }
  }
}

# Tenant id for the vault. Not the principal given its access policy: a person's local plan
# would read their own object id here and propose swapping the policy to them, so the apply
# identity is looked up by name instead, as modules/factory does.
data "azurerm_client_config" "current" {
  count = var.postgres_enabled ? 1 : 0
}

data "azuread_service_principal" "github_actions" {
  count = var.postgres_enabled ? 1 : 0

  display_name = local.github_actions_app_name
}

locals {
  github_actions_app_name = "github-actions-iac"

  postgres_admin_login = "quarkadmin"
  postgres_database    = "quark"

  # The admin password goes to two write-only arguments, the server's and the vault
  # secret's. Neither is ever re-sent unless its version moves, so they share one: bump
  # this to rotate, and both get the same new password in the same apply.
  postgres_password_version = 1

  database_url_secret_name = "quark-database-url"
  identity_name            = "id-${var.name}"

  # Where the db-url container writes the URL and the quark container reads it. An
  # empty_dir: scratch space on the container group's host that goes away with the group,
  # and never the data share, which outlives it and can be downloaded with the account key.
  database_url_dir  = "/run/quark-db"
  database_url_file = "${local.database_url_dir}/url"
}
