# DigitalOcean Quark Infrastructure

Parallel Terraform stack deploying `quark-instance`, `quark-headscale`, and DigitalOcean DNS onto DigitalOcean while
leaving `azure/autobutler/` untouched.

## Scope

This stack manages:

- DigitalOcean DNS apex domain `autobutler.org` (`digitalocean_domain.autobutler`) serving records for the delegated
  `ts` and `cloud` labels.
- `digitalocean/modules/quark-instance/`: x86_64 Droplet running Quark + Caddy behind a Reserved IP, persistent Block
  Storage volume mounted at `/mnt/quark-data`, and a Managed PostgreSQL 17 cluster in the same VPC.
- `digitalocean/modules/headscale/`: x86_64 Droplet running Headscale, nginx/certbot, and the provisioning service built
  from `provisioning/` (`provisioning-v1.0.0`), with `/var/lib/headscale` and `/etc/letsencrypt` bind-mounted from a
  persistent Block Storage volume and a static Reserved IP.

Azure keeps `quarkrelease` (release and NixOS OTA artifact storage) and `stautobutlertfstate` (Terraform remote state
for both stacks) for now. `factory`, `schmeide`, `ci-cluster` (Errand), and `goatcounter` are intentionally omitted
from this stack.

## Prerequisites and local auth

Export `DIGITALOCEAN_TOKEN` and log in to Azure (for the `stautobutlertfstate` remote state backend) before running
`make do/init`, `make do/plan`, or `make do/apply-*` (use `gmake` on macOS):

```bash
az login
export DIGITALOCEAN_TOKEN="<custom-scoped-api-token>"
```

Terraform reads all credentials from environment variables and Azure CLI / OIDC. No credential belongs in a `.tf` file,
a `TF_VAR_*`, or a planfile.

## GitHub Actions authentication: token vs. OAuth

Use a **custom-scoped API token** — not OAuth — for GitHub Actions:

- DigitalOcean does not offer native GitHub Actions OIDC federation like Azure Entra ID.
- DigitalOcean OAuth apps are interactive 3-legged browser consent flows for user-facing apps, not headless CI runners.
- Scope `DIGITALOCEAN_TOKEN` strictly to what this stack manages (Droplets, Volumes, Reserved IPs, VPCs, Firewalls, SSH
  Keys, Databases, Domains, and Projects) and store it on the GitHub `production` environment.
- `plan-digitalocean.yml` and `apply-digitalocean.yml` log in to Azure via OIDC (`vars.AZURE_*`) only to read/write
  state in `stautobutlertfstate`, and pass `secrets.DIGITALOCEAN_TOKEN` to Terraform.
- If you later move state and `quarkrelease` to DigitalOcean Spaces, generate a Spaces key at that time and run
  `terraform init -migrate-state`.

## Commands

Run from the repo root (use `gmake` on macOS):

```bash
make do/lock       # regenerate four-platform .terraform.lock.hcl (offline)
make do/init       # connect to the stautobutlertfstate backend
make do/plan       # write digitalocean/autobutler/planfile.tfplan (-lock=false)
make do/plan/show  # print the saved plan
make do/output     # print stack outputs
make check         # format + lint + markdown + bicep + validate (both stacks) + go
```

## DNS delegation and Headscale state warning

DigitalOcean's `/v2/domains` API only accepts apex domains, so this stack registers `autobutler.org`. Keep the apex NS
records at Porkbun (so GitHub Pages, `demo.autobutler.org`, and mail forwarding stay untouched), and delegate only the
`ts` and `cloud` labels via NS records at Porkbun to:

- `ns1.digitalocean.com`
- `ns2.digitalocean.com`
- `ns3.digitalocean.com`

**Important — Headscale does NOT migrate automatically when DNS flips.** Before switching Porkbun NS records for
`ts.autobutler.org`:

1. Briefly stop Headscale on the Azure VM.
2. Copy `/var/lib/headscale/db.sqlite`, `/var/lib/headscale/noise_private.key`, and
   `/var/lib/headscale/provisioning-household.key` (plus `/etc/letsencrypt` if desired) onto the DigitalOcean Droplet's
   Block Storage volume under `/mnt/headscale-data/headscale/` (owned by `headscale:headscale`).
3. Restart `headscale` and `quark-provisioning` on the DigitalOcean Droplet, then flip the `ts` NS records.

Skipping that copy generates a fresh tailnet database and household key, which forces every enrolled Quark to
re-enroll.

## Post-apply seeding for `quark-instance`

No database password passes through Terraform or Droplet `user_data`. After the first apply:

1. Read the generated password for user `quark` on cluster `psql-autobutler-quark` from the DigitalOcean control panel
   or API.
2. SSH into the `quark-instance` Droplet (`quark@<quark_instance_public_ip>`) and write
   `/mnt/quark-data/config/quark.env` (`0600 root:root`):

   ```bash
   QUARK_DATABASE_URL=postgres://quark:<password>@<quark_instance_postgres_private_host>:<port>/quark?sslmode=require
   ```

3. Start the service:

   ```bash
   sudo systemctl start quark.service
   ```

The file lives on the `prevent_destroy` Block Storage volume, so subsequent `quark_instance_version` bumps replace the
Droplet without losing `quark.env`, `/var/lib/quark`, or Caddy's ACME certificates.

## Differences from Azure

- **x86_64 only**: DigitalOcean does not offer ARM64 Droplets, so both hosts run `ubuntu-24-04-x64` (`amd64`).
- **Block Storage for durable state**: Both `quark-instance` and `headscale` store durable state on `prevent_destroy`
  Block Storage volumes and bind static `prevent_destroy` Reserved IPs, so Droplet replacements preserve state and IPs.
- **No native Key Vault**: Secrets are seeded directly onto the persistent Block Storage volume (`quark.env`) or
  generated on the host (`provisioning-household.key`).
- **PostgreSQL extensions**: DigitalOcean Managed PostgreSQL 17 supports `CREATE EXTENSION pg_trgm` and
  `CREATE EXTENSION unaccent` without an allow-list configuration resource.
- **State and release artifacts stay on Azure for now**: `stautobutlertfstate` holds this stack's state blob
  (`digitalocean/autobutler.tfstate`) and `quarkrelease` continues serving releases and NixOS OTA artifacts until a
  separate Spaces migration stage (see `#148`).
