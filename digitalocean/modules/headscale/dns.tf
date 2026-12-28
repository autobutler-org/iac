resource "digitalocean_record" "headscale" {
  count = var.dns_zone_name != null ? 1 : 0

  domain = var.dns_zone_name
  type   = "A"
  name   = trimsuffix(var.headscale_domain, ".${var.dns_zone_name}")
  value  = digitalocean_reserved_ip.this.ip_address
  ttl    = 300
}

resource "digitalocean_record" "push_relay" {
  count = var.dns_zone_name != null ? 1 : 0

  domain = var.dns_zone_name
  type   = "A"
  name   = trimsuffix(var.push_relay_domain, ".${var.dns_zone_name}")
  value  = digitalocean_reserved_ip.this.ip_address
  ttl    = 300
}
