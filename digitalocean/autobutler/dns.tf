# DigitalOcean DNS domain for autobutler.org.
#
# DigitalOcean's /v2/domains API only accepts apex domains (subdomain zones like
# ts.autobutler.org or cloud.autobutler.org are rejected with HTTP 422).
#
# autobutler.org's apex NS records stay at Porkbun, leaving GitHub Pages,
# demo.autobutler.org, and Porkbun mail forwarding/SPF untouched. Only the `ts`, `cloud`,
# and `releases` labels are delegated via NS records at Porkbun to
# ns1/ns2/ns3.digitalocean.com, and DigitalOcean serves quark.ts, quark.cloud, and
# quark.releases records authoritatively from here.
resource "digitalocean_domain" "autobutler" {
  name = var.dns_zone
}
