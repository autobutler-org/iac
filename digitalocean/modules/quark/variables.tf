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
