# DigitalOcean DNS zone for autobutler.org.
#
# Apex NS records move from Porkbun to ns1/ns2/ns3.digitalocean.com so DigitalOcean can
# issue and renew Let's Encrypt certificates for Spaces CDN (quark.releases.autobutler.org)
# and serve the entire zone from Terraform.
#
# Apply these records to DigitalOcean DNS and verify them against @ns1.digitalocean.com
# BEFORE flipping apex nameservers at Porkbun.
resource "digitalocean_domain" "autobutler" {
  name = var.dns_zone
}

# Apex A records for GitHub Pages.
resource "digitalocean_record" "github_pages_apex" {
  for_each = toset([
    "185.199.108.153",
    "185.199.109.153",
    "185.199.110.153",
    "185.199.111.153",
  ])

  domain = digitalocean_domain.autobutler.name
  type   = "A"
  name   = "@"
  value  = each.value
  ttl    = 300
}

resource "digitalocean_record" "www" {
  domain = digitalocean_domain.autobutler.name
  type   = "CNAME"
  name   = "www"
  value  = "autobutler-org.github.io."
  ttl    = 300
}

resource "digitalocean_record" "quark_site" {
  domain = digitalocean_domain.autobutler.name
  type   = "CNAME"
  name   = "quark"
  value  = "autobutler-org.github.io."
  ttl    = 300
}

resource "digitalocean_record" "errand_site" {
  domain = digitalocean_domain.autobutler.name
  type   = "CNAME"
  name   = "errand"
  value  = "autobutler-org.github.io."
  ttl    = 300
}

resource "digitalocean_record" "lingua_site" {
  domain = digitalocean_domain.autobutler.name
  type   = "CNAME"
  name   = "lingua"
  value  = "autobutler-org.github.io."
  ttl    = 300
}

# The GoatCounter VM is still on Azure (azure/autobutler/goatcounter.tf), and this zone does
# not delegate `cloud` to Azure DNS, so the address is written out. It is that VM's static
# public IP. Move it with the VM.
resource "digitalocean_record" "goatcounter" {
  domain = digitalocean_domain.autobutler.name
  type   = "A"
  name   = "goatcounter.cloud"
  value  = "4.227.213.139"
  ttl    = 300
}

resource "digitalocean_record" "demo" {
  domain = digitalocean_domain.autobutler.name
  type   = "CNAME"
  name   = "demo"
  value  = "autobutlerdemo.azurewebsites.net."
  ttl    = 300
}

# Porkbun email forwarding (works with external nameservers once these records exist).
resource "digitalocean_record" "porkbun_mx_1" {
  domain   = digitalocean_domain.autobutler.name
  type     = "MX"
  name     = "@"
  priority = 10
  value    = "fwd1.porkbun.com."
  ttl      = 300
}

resource "digitalocean_record" "porkbun_mx_2" {
  domain   = digitalocean_domain.autobutler.name
  type     = "MX"
  name     = "@"
  priority = 20
  value    = "fwd2.porkbun.com."
  ttl      = 300
}

resource "digitalocean_record" "spf" {
  domain = digitalocean_domain.autobutler.name
  type   = "TXT"
  name   = "@"
  value  = "v=spf1 include:_spf.porkbun.com ~all"
  ttl    = 300
}

resource "digitalocean_record" "dmarc" {
  domain = digitalocean_domain.autobutler.name
  type   = "TXT"
  name   = "_dmarc"
  value  = "v=DMARC1; p=quarantine; rua=mailto:25f8c5e6@mxtoolbox.dmarc-report.com; ruf=mailto:25f8c5e6@forensics.dmarc-report.com; fo=1"
  ttl    = 300
}

resource "digitalocean_record" "dkim" {
  domain = digitalocean_domain.autobutler.name
  type   = "TXT"
  name   = "default._domainkey"
  value  = "v=DKIM1; k=rsa; p=MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQDlj4EyuIYSTs9mEB/s/0W+c0+yZiJCLwdlQ4Jtai4e6mXOjU0Ycn81AhVDXeC19YkmUU+lqJnXUwdkwLbE2QpTfVQdEy2496sCVlxYGEn6mx+o9Jho1P7ItUtKXzAC+hWnwpw+atsLmzgSXROWxQUAafGdghUsPOBXZsZGSZvrGwIDAQAB"
  ttl    = 300
}

resource "digitalocean_record" "google_site_verification" {
  domain = digitalocean_domain.autobutler.name
  type   = "TXT"
  name   = "@"
  value  = "google-site-verification=BBoSytWvfEDuqu_ojPHLD5Kf8MQ0-h6FaVl7kDcIrXI"
  ttl    = 300
}

resource "digitalocean_record" "demo_asuid" {
  domain = digitalocean_domain.autobutler.name
  type   = "TXT"
  name   = "asuid.demo"
  value  = "C47D5F1DB03240DF252358391EF530C425CA4F1CE7C927F5B650EB886A56224C"
  ttl    = 300
}
