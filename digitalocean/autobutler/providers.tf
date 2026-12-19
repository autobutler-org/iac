# Authentication comes from environment variables:
#   DIGITALOCEAN_TOKEN
#   SPACES_ACCESS_KEY_ID
#   SPACES_SECRET_ACCESS_KEY
#
# Spaces keys are required by digitalocean_spaces_bucket (which calls DigitalOcean's S3
# Spaces API rather than the REST API token). Remote state stays in stautobutlertfstate
# on Azure for now, so no AWS_* env vars are needed.
provider "digitalocean" {}
