# Azure DNS for internet-facing services under cloud.autobutler.org.
#
# autobutler.org itself stays at Porkbun, deliberately. Delegating the apex would move
# GitHub Pages, demo.autobutler.org and -- the part that actually bites -- Porkbun's mail
# forwarding (MX to fwd1.porkbun.com) and its SPF include. That is a lot of blast radius
# for a handful of A records, and mail breakage is the kind that goes unnoticed for a week.
#
# quark.autobutler.org could not be used either: it is the CNAME for the quark website.
#
# ONE-TIME MANUAL STEP: after the first apply, read `cloud_dns_zone_nameservers` and create
# the matching NS records for `cloud` at Porkbun. Until that delegation exists nothing under
# the zone resolves. Records inside the zone are managed from here from then on.
resource "azurerm_resource_group" "dns" {
  name     = "autobutler-dns"
  location = var.location
  tags     = local.tags
}

resource "azurerm_dns_zone" "cloud" {
  name                = var.cloud_dns_zone
  resource_group_name = azurerm_resource_group.dns.name
  tags                = local.tags
}
