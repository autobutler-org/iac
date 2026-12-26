# subscription_id is not set here on purpose. It comes from ARM_SUBSCRIPTION_ID, which the
# Makefile derives from the `azure/<subscription>/` directory this root module lives in --
# so the directory name is the single source of truth for which subscription gets touched,
# and no subscription GUID has to be kept in sync across root modules.
#
# Running terraform directly, outside `make`, needs it exported:
#   export ARM_SUBSCRIPTION_ID=$(az account show --subscription autobutler --query id -o tsv)
provider "azurerm" {
  features {
    # The Errand and factory vaults stay recoverable for their 7-day soft-delete window
    # after iac#165 destroys them, instead of being purged on the spot.
    key_vault {
      purge_soft_delete_on_destroy = false
    }
  }
}

# Nothing here uses these any more. Terraform still needs them to drop the Errand and
# factory resources from state. Remove them, their pins in backend.tf and removed.tf once
# iac#165 has applied.
provider "azuread" {}

provider "helm" {}

# State still names this alias, which tflint cannot see.
# tflint-ignore: terraform_unused_declarations
provider "helm" {
  alias = "factory"
}

provider "random" {}
