# Authentication comes from environment variables:
#   DIGITALOCEAN_TOKEN
#   SPACES_ACCESS_KEY_ID
#   SPACES_SECRET_ACCESS_KEY
#
# Spaces keys are required by digitalocean_spaces_bucket (which calls DigitalOcean's S3
# Spaces API rather than the REST API token) and by the S3 remote state backend pointing at
# the private autobutler-tfstate Space. The Makefile maps SPACES_* to AWS_* automatically.
provider "digitalocean" {}
