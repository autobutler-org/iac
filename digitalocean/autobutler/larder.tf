# The bucket of the Larder pilot on the errand-pilot cluster. See LARDER.md.
#
# It holds only a cache, encrypted by Larder, so it can go together with the pilot. Its key is made
# by hand, as for the release bucket, so that no secret lands in Terraform state.
resource "digitalocean_spaces_bucket" "larder" {
  name          = "autobutler-larder-pilot"
  region        = var.region
  acl           = "private"
  force_destroy = true

  # Covers a server killed between starting an upload and recording it.
  lifecycle_rule {
    id                                     = "abort-unfinished-uploads"
    enabled                                = true
    abort_incomplete_multipart_upload_days = 1
  }
}
