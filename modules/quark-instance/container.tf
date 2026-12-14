locals {
  hostname = "${var.dns_record_name}.${var.dns_zone_name}"

  # Everything the container group needs to reach PostgreSQL hangs off this, not off
  # postgres_enabled, so creating the server, vault and identity leaves the running group
  # alone until the data has been moved.
  postgres_backend = var.database_backend == "postgres"
}

# One quark server behind Caddy for TLS. Quark serves plain HTTP on 8080 and its docs say
# not to expose that to the internet, so only Caddy's 80/443 are public. Caddy reaches
# quark over localhost, which is in quark's default QUARK_TRUSTED_PROXIES, so per-client
# login rate limiting works without setting it.
#
# Any change to a container forces a replacement of the whole group, so a version bump is
# a short outage and a new public IP. The Azure FQDN stays the same, which is why dns.tf
# CNAMEs to it rather than holding the IP.
resource "azurerm_container_group" "quark" {
  name                = var.name
  resource_group_name = var.resource_group_name
  location            = var.location
  os_type             = "Linux"
  ip_address_type     = "Public"
  dns_name_label      = var.dns_name_label
  restart_policy      = "Always"

  dynamic "identity" {
    for_each = local.postgres_backend ? [azurerm_user_assigned_identity.quark[0].id] : []

    content {
      type         = "UserAssigned"
      identity_ids = [identity.value]
    }
  }

  container {
    name   = "quark"
    image  = "ghcr.io/autobutler-org/quark:${var.quark_version}"
    cpu    = var.cpu
    memory = var.memory_gb

    # Quark reads its PostgreSQL URL only from QUARK_DATABASE_URL, and an ACI environment
    # variable, secure_environment_variables included, is stored in state. So the URL is
    # handed over as a file by the db-url container below, and this wrapper exports it and
    # execs the image's own `quark serve`. The containers of a group start together, hence
    # the wait. Two minutes and then exit 1 rather than wait forever: the restart policy
    # retries, and a crash loop in `az container show` says more than a silent hang.
    commands = local.postgres_backend ? ["sh", "-c", <<-EOT
      i=0
      until [ -s ${local.database_url_file} ]; do
        i=$((i + 1))
        if [ "$i" -gt 120 ]; then
          echo "no database URL in ${local.database_url_file} after 120s: see the db-url container's logs" >&2
          exit 1
        fi
        sleep 1
      done
      QUARK_DATABASE_URL="$(cat ${local.database_url_file})"
      export QUARK_DATABASE_URL
      exec quark serve
    EOT
    ] : null

    environment_variables = local.postgres_backend ? { QUARK_DB_BACKEND = "postgres" } : null

    # Not exposed: listed so Caddy has something to proxy to on localhost.
    ports {
      port = 8080
    }

    volume {
      name                 = "quark"
      mount_path           = "/var/lib/quark"
      share_name           = azurerm_storage_share.quark.name
      storage_account_name = azurerm_storage_account.data.name
      storage_account_key  = azurerm_storage_account.data.primary_access_key
    }

    dynamic "volume" {
      for_each = local.postgres_backend ? [local.database_url_dir] : []

      content {
        name       = "db-url"
        mount_path = volume.value
        read_only  = true
        empty_dir  = true
      }
    }
  }

  # Fetches the database URL from the vault with the group's identity and leaves it in the
  # shared empty_dir for the quark container.
  #
  # A sidecar and not an init_container, which would be the natural fit: ACI does not give
  # init containers the group's managed identities ("they can't use ports, IP address and
  # managed identities if configured for the container group", ACI init container docs).
  # Nor can the quark container fetch the URL itself: its image ships no curl and no TLS
  # client a shell can drive, and Key Vault is HTTPS only.
  #
  # It stays up, asleep, after writing the file. With restart_policy Always, a container that
  # exits is restarted, which here would mean fetching the secret again forever.
  #
  # From MCR, not Docker Hub, for the rate limit described on the caddy container. Pinned,
  # because the group is only replaced on a change, so a floating tag would be whatever it
  # was at the last version bump. Renovate does not track it; bump it by hand if az ever
  # stops working against Key Vault.
  dynamic "container" {
    for_each = local.postgres_backend ? [azurerm_user_assigned_identity.quark[0].client_id] : []

    content {
      name   = "db-url"
      image  = "mcr.microsoft.com/azure-cli:2.94.1"
      cpu    = 0.25
      memory = 0.5

      # Retries, because the identity endpoint can take a few seconds to answer for a group
      # that has just started. Written to a temporary name and renamed, so the quark
      # container never reads a half-written URL.
      commands = ["sh", "-c", <<-EOT
        until az login --identity --client-id ${container.value} --allow-no-subscriptions --output none; do
          echo "az login --identity failed, retrying" >&2
          sleep 5
        done
        until az keyvault secret show --vault-name ${azurerm_key_vault.quark[0].name} --name ${local.database_url_secret_name} --query value --output tsv > ${local.database_url_file}.tmp; do
          echo "reading ${local.database_url_secret_name} from ${azurerm_key_vault.quark[0].name} failed, retrying" >&2
          sleep 5
        done
        mv ${local.database_url_file}.tmp ${local.database_url_file}
        exec sleep infinity
      EOT
      ]

      volume {
        name       = "db-url"
        mount_path = local.database_url_dir
        empty_dir  = true
      }
    }
  }

  container {
    name = "caddy"
    # The official image, copied into GHCR by .github/workflows/mirror-caddy.yml. ACI pulls
    # anonymously out of shared Azure IPs, and Docker Hub and ECR Public both rate-limit
    # those pulls ("An error response is received from the docker registry ..."). GHCR is
    # where quark's image already comes from, and it does not.
    image  = "ghcr.io/autobutler-org/caddy:2"
    cpu    = 0.25
    memory = 0.5

    commands = ["caddy", "reverse-proxy", "--from", local.hostname, "--to", "localhost:8080"]

    ports {
      port = 80
    }

    ports {
      port = 443
    }

    volume {
      name                 = "caddy"
      mount_path           = "/data"
      share_name           = azurerm_storage_share.caddy.name
      storage_account_name = azurerm_storage_account.data.name
      storage_account_key  = azurerm_storage_account.data.primary_access_key
    }
  }

  exposed_port {
    port = 80
  }

  exposed_port {
    port = 443
  }

  tags = var.tags

  depends_on = [azurerm_key_vault_access_policy.instance]
}
