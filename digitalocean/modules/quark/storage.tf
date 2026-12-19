# Publicly readable and listable Spaces bucket for Quark release and NixOS OTA
# artifacts, mirroring the Azure release account in modules/quark/storage.tf so
# GoReleaser and NixOS OTA workflows can dual-publish during migration.
#
# Terraform creates the Space itself using the IaC Full Access Spaces key passed via
# environment variables (SPACES_ACCESS_KEY_ID / SPACES_SECRET_ACCESS_KEY). No Spaces
# key resource is managed here so no secret key lands in Terraform state: after apply,
# an operator generates a bucket-scoped Read/Write key in DigitalOcean and stores it in
# autobutler-org/quark for GoReleaser and NixOS OTA publishing.
resource "digitalocean_spaces_bucket" "releases" {
  name   = var.bucket_name
  region = var.region
  acl    = "public-read"

  versioning {
    enabled = true
  }

  # Every published Quark release and NixOS OTA artifact lives here; losing the bucket
  # breaks upgrades for every appliance pointed at release_base_url.
  lifecycle {
    prevent_destroy = true
  }
}

# Explicit bucket policy so anonymous clients can both fetch artifacts and list the
# bucket prefix. Canned acl = "public-read" alone is not guaranteed to allow ListBucket
# consistently across S3 clients.
resource "digitalocean_spaces_bucket_policy" "public_read" {
  region = digitalocean_spaces_bucket.releases.region
  bucket = digitalocean_spaces_bucket.releases.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "PublicListBucket"
        Effect    = "Allow"
        Principal = "*"
        Action    = ["s3:ListBucket"]
        Resource  = ["arn:aws:s3:::${digitalocean_spaces_bucket.releases.name}"]
      },
      {
        Sid       = "PublicReadObjects"
        Effect    = "Allow"
        Principal = "*"
        Action    = ["s3:GetObject"]
        Resource  = ["arn:aws:s3:::${digitalocean_spaces_bucket.releases.name}/*"]
      },
    ]
  })
}
