terraform {
  # Pinned to the minor to stay aligned with azure/autobutler/backend.tf and CI.
  required_version = "~> 1.16"

  # State lives in a private, versioned DigitalOcean Space (`autobutler-tfstate`) so the
  # DigitalOcean root module and CI workflows have zero Azure dependencies.
  # Bootstrap and migrate via `./bootstrap/digitalocean-state.bash`.
  backend "s3" {
    endpoints = {
      s3 = "https://nyc3.digitaloceanspaces.com"
    }
    bucket = "autobutler-tfstate"
    key    = "digitalocean/autobutler.tfstate"
    region = "us-east-1"

    skip_credentials_validation = true
    skip_requesting_account_id  = true
    skip_metadata_api_check     = true
    skip_region_validation      = true
    skip_s3_checksum            = true

    use_lockfile = true
  }

  required_providers {
    digitalocean = {
      source  = "digitalocean/digitalocean"
      version = "~> 2.113"
    }
  }
}
