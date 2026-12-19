terraform {
  # Pinned to the minor to stay aligned with azure/autobutler/backend.tf and CI.
  required_version = "~> 1.16"

  # State stays in Azure's existing stautobutlertfstate storage account while Azure still
  # hosts quarkrelease. That avoids creating a separate Spaces state bucket or managing
  # Spaces keys just to deploy quark-instance and quark-headscale on DigitalOcean.
  # Migrating this state file to DigitalOcean Spaces later is a one-command
  # `terraform init -migrate-state`.
  backend "azurerm" {
    storage_account_name = "stautobutlertfstate"
    container_name       = "tfstate"
    key                  = "digitalocean/autobutler.tfstate"
    use_azuread_auth     = true
    subscription_id      = "8add0a4f-6638-4cf3-95bd-cd46ab3ca970"
    tenant_id            = "76a63a4b-ede4-4cbd-bcda-285b1a0dc847"
  }

  required_providers {
    digitalocean = {
      source  = "digitalocean/digitalocean"
      version = "~> 2.113"
    }
  }
}
