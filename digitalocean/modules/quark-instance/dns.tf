resource "digitalocean_record" "quark" {
  domain = var.dns_zone_name
  type   = "A"
  name   = var.dns_record_name
  value  = digitalocean_reserved_ip.this.ip_address
  ttl    = 300
}
