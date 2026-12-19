locals {
  # DigitalOcean tags are flat strings restricted to [a-zA-Z0-9:_-] (no slashes or dots).
  tags = distinct(concat(
    [
      "managed-by:terraform",
      "repo:autobutler-org-iac",
      "env:autobutler",
    ],
    var.tags,
  ))
}

# Registered once at the account level so every Droplet module references the same key
# without colliding on DigitalOcean's unique-fingerprint constraint.
resource "digitalocean_ssh_key" "operator" {
  name       = "autobutler-operator"
  public_key = var.operator_ssh_public_key
}

resource "digitalocean_project" "autobutler" {
  name        = "autobutler"
  description = "AutoButler Quark infrastructure on DigitalOcean."
  purpose     = "Service or API"
  environment = "Production"

  # DigitalOcean does not allow toggling is_default via the Projects API once a project
  # is marked as the account default.
  lifecycle {
    ignore_changes = [is_default]
  }
}

resource "digitalocean_project_resources" "autobutler" {
  project = digitalocean_project.autobutler.id

  resources = concat(
    [
      digitalocean_domain.autobutler.urn,
    ],
    module.quark.project_resource_urns,
    module.quark_instance.project_resource_urns,
    module.quark_headscale.project_resource_urns,
  )
}
