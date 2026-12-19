variable "bucket_name" {
  description = "Globally unique DigitalOcean Spaces bucket name holding Quark release and NixOS OTA artifacts."
  type        = string
  default     = "autobutler-quark-releases"
}

variable "region" {
  description = "DigitalOcean Spaces region slug where the release bucket is created."
  type        = string
  default     = "nyc3"
}

variable "cdn_ttl" {
  description = "Cache TTL in seconds for the Spaces CDN endpoint. Kept at the 60s minimum so NixOS OTA latest.json stays fresh."
  type        = number
  default     = 60
}

variable "dns_zone_name" {
  description = "DigitalOcean DNS domain hosting the optional custom CDN CNAME record."
  type        = string
  default     = null
}

variable "dns_record_name" {
  description = "Zone-relative hostname of the optional custom CDN CNAME record (for example: quark.releases)."
  type        = string
  default     = null

  validation {
    condition     = (var.dns_zone_name == null) == (var.dns_record_name == null)
    error_message = "dns_zone_name and dns_record_name must either both be set or both be null."
  }
}
