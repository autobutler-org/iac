# DigitalOcean Quark Infrastructure

Parallel Terraform stack deploying `quark` (DigitalOcean Spaces release bucket), `quark-instance`, `quark-headscale`, and
DigitalOcean DNS onto DigitalOcean while leaving `azure/autobutler/` untouched.

## Scope

This stack manages:

- DigitalOcean DNS apex domain `autobutler.org` (`digitalocean_domain.autobutler`) managing the full zone (GitHub Pages,
  `demo`, Porkbun email forwarding MX/SPF/DMARC/DKIM, Google verification, `quark.cloud`, `quark.ts`, and
  `quark.releases`).
- `digitalocean/modules/quark/`: public-read + listable Spaces bucket (`autobutler-quark-releases`) fronted by a Spaces
  CDN (`60s` TTL) with a Let's Encrypt certificate at `quark.releases.autobutler.org` (Spaces CDN auto-manages its
  DNS `CNAME` record) for GoReleaser and NixOS OTA dual-publish alongside Azure's `quarkrelease` account (no Spaces
  keys stored in Terraform state).
- `digitalocean/modules/quark-instance/`: x86_64 Droplet running Quark + Caddy behind a Reserved IP, persistent Block
  Storage volume mounted at `/mnt/quark-data`, and a Managed PostgreSQL 17 cluster in the same VPC.
- `digitalocean/modules/headscale/`: x86_64 Droplet running Headscale, nginx/certbot, and the provisioning service built
  from `provisioning/` (`provisioning-v1.0.0`), with `/var/lib/headscale` and `/etc/letsencrypt` bind-mounted from a
  persistent Block Storage volume and a static Reserved IP. It also runs Quark's iPhone push relay, `cmd/push-relay` from
  `autobutler-org/quark`, at `quark.push.autobutler.org`.
- `errand.tf`: a small Kubernetes cluster for the Errand pilot, which ends on 2027-01-31. See [ERRAND.md](ERRAND.md).
- `larder.tf`: the bucket of a package cache for that cluster's jobs. See [LARDER.md](LARDER.md).
- `fob-cluster.yaml`, `fob-values.yaml`: a secret store on that cluster, with made-up secrets. See [FOB.md](FOB.md).

Azure keeps `quarkrelease` (dual-publish target until everyone updates) and `stautobutlertfstate` (Azure stack remote
state). DigitalOcean keeps its own remote state in the private, versioned `autobutler-tfstate` Space (see
`bootstrap/README.md`). `schmeide` and `goatcounter` are intentionally omitted from this stack.

## Prerequisites and local auth

Export `DIGITALOCEAN_TOKEN` plus a **Full Access** Spaces key (`SPACES_ACCESS_KEY_ID` and `SPACES_SECRET_ACCESS_KEY`)
before running `make bootstrap/do`, `make do/init`, `make do/plan`, or `make do/apply-*` (use `gmake` on macOS):

```bash
export DIGITALOCEAN_TOKEN="<custom-scoped-api-token>"
export SPACES_ACCESS_KEY_ID="<full-access-spaces-key>"
export SPACES_SECRET_ACCESS_KEY="<full-access-spaces-secret>"
```

Or keep the three as `NAME=value` lines in a `.env` at the root of the repository, which git ignores, and load them with
`set -a; . ./.env; set +a`.

DigitalOcean's Terraform provider uses the S3 Spaces API — not `DIGITALOCEAN_TOKEN` — to create and manage
`digitalocean_spaces_bucket` resources. Remote state lives in the private `autobutler-tfstate` Space via Terraform's
S3 backend (`use_lockfile = true`), and the Makefile maps `SPACES_*` to `AWS_*` automatically (no `az login` needed
for DigitalOcean commands; `az login` is only needed once when running `./bootstrap/digitalocean-state.bash migrate`
to copy the existing state blob from Azure). No credential belongs in a `.tf` file, a `TF_VAR_*`, or a planfile.

## GitHub Actions authentication: token vs. OAuth

Use a **custom-scoped API token** and **Spaces access keys** — not OAuth — for GitHub Actions:

- DigitalOcean does not offer native GitHub Actions OIDC federation like Azure Entra ID.
- DigitalOcean OAuth apps are interactive 3-legged browser consent flows for user-facing apps, not headless CI runners.
- Scope `DIGITALOCEAN_TOKEN` strictly to what this stack manages (Droplets, Volumes, Reserved IPs, VPCs, Firewalls, SSH
  Keys, Databases, Domains, CDNs, Certificates, Projects, and Kubernetes) and store it along with the Full Access
  `SPACES_ACCESS_KEY_ID` and `SPACES_SECRET_ACCESS_KEY` on the GitHub `production` environment.
- `plan.yml` and `apply.yml` each run parallel Azure and DigitalOcean jobs (`plan-digitalocean` and
  `apply-digitalocean`). The DigitalOcean jobs authenticate solely with `DIGITALOCEAN_TOKEN`,
  `SPACES_ACCESS_KEY_ID`, and `SPACES_SECRET_ACCESS_KEY` — no Azure login or credentials are used.
- After `autobutler-quark-releases` is created, generate a separate **bucket-scoped** (Read/Write on
  `autobutler-quark-releases` only) Spaces key and store it in `autobutler-org/quark` for GoReleaser and NixOS OTA
  dual-publishing. Keeping that key out of Terraform keeps its secret out of state.

## Commands

Run from the repo root (use `gmake` on macOS):

```bash
make bootstrap/do  # create private, versioned autobutler-tfstate Space (idempotent)
make do/lock       # regenerate four-platform .terraform.lock.hcl (offline)
make do/init       # connect to the autobutler-tfstate Spaces backend
make do/plan       # write digitalocean/autobutler/planfile.tfplan (-lock=false)
make do/plan/show  # print the saved plan
make do/output     # print stack outputs
make check         # format + lint + markdown + bicep + validate (both stacks) + go
```

## DNS delegation and Headscale state warning

All `autobutler.org` records live in `digitalocean/autobutler/dns.tf` (GitHub Pages apex `A` records, `www`/`quark`/
`demo` `CNAME`s, Porkbun email forwarding `MX`/`SPF`/`DMARC`/`DKIM`, verification `TXT`s, plus `quark.cloud`,
`quark.ts`, and `quark.releases`). Point the apex `autobutler.org` nameservers at Porkbun to:

- `ns1.digitalocean.com`
- `ns2.digitalocean.com`
- `ns3.digitalocean.com`

DigitalOcean requires apex nameservers on DigitalOcean to issue and renew Let's Encrypt certificates for Spaces CDN
(`quark.releases.autobutler.org`). Apply and verify records against `@ns1.digitalocean.com` before switching apex
nameservers.

**Important — Headscale does NOT migrate automatically when DNS flips.** Before switching Porkbun NS records for
`ts.autobutler.org`:

1. Briefly stop Headscale on the Azure VM.
2. Copy `/var/lib/headscale/db.sqlite`, `/var/lib/headscale/noise_private.key`, and
   `/var/lib/headscale/provisioning-household.key` (plus `/etc/letsencrypt` if desired) onto the DigitalOcean Droplet's
   Block Storage volume under `/mnt/headscale-data/headscale/` (owned by `headscale:headscale`).
3. Restart `headscale` and `quark-provisioning` on the DigitalOcean Droplet, then flip the `ts` NS records.

Skipping that copy generates a fresh tailnet database and household key, which forces every enrolled Quark to
re-enroll.

## iPhone push relay key

The relay signs its calls to Apple with an APNs key, which is put on the Headscale Droplet's volume by hand so that it
never reaches Terraform or its state. The relay stays off until the key is there.

1. In the Apple Developer portal, create a key with **Apple Push Notifications service** turned on, for team `4NK7MWUA57`.
   The `.p8` file can be downloaded only once. Note the 10-character key ID.
2. Copy it over and start the relay, with the key ID in place of `ABCDE12345`:

   ```bash
   host=quark@quark.ts.autobutler.org
   dir=/mnt/headscale-data/push-relay
   ssh "$host" "sudo install -m 0600 /dev/stdin $dir/apns.p8" < AuthKey_ABCDE12345.p8
   echo APNS_KEY_ID=ABCDE12345 | ssh "$host" "sudo install -m 0600 /dev/stdin $dir/apns.env"
   ssh "$host" sudo systemctl restart quark-push-relay
   curl https://quark.push.autobutler.org/healthz
   ```

To replace the key, do the same with the new one, then revoke the old one in the portal. The key survives a replaced
Droplet.

The relay's site has no nginx logs, because the relay promises not to log who calls it. Its own log, which names no
device or address, is in `journalctl -u quark-push-relay`.

## Automatic `quark.env` configuration for `quark-instance`

Cloud-init writes `/mnt/quark-data/config/quark.env` (`0600 root:root`) automatically on boot using the Managed
PostgreSQL cluster's `doadmin` credentials over the private VPC endpoint, so no manual SSH seeding is required.
Interpolating the sensitive cluster password into `templatefile()` marks `digitalocean_droplet.this.user_data` as
`(sensitive value)` in Terraform plan output.

Because `quark.env` lives on the `prevent_destroy` Block Storage volume, subsequent cloud-init or infra changes replace
the Droplet and rewrite `quark.env` from Terraform without losing `/var/lib/quark` or Caddy's ACME certificates.

## Quark updates without failed requests

`digitalocean/autobutler/quark.version` holds the pinned `QUARK_VERSION=<semver>` tag tracked by Renovate. Merging a
version bump does **not** replace the Droplet:

- `quark-update.timer` polls `quark_instance_version_url` every minute (no GitHub Actions SSH secret required).
- Quark runs in one of two slots, `quark@8080` and `quark@8081`. `/usr/local/sbin/quark-update` pulls the new image,
  starts it in the idle slot, waits up to 5 minutes for `/api/v1/health/ready`, and then stops the old slot. Both slots
  use the same database and files, in Quark's multi-instance mode.
- Caddy checks both slots four times a second and sends requests to a ready one, so an update fails no requests.
- A version that never becomes ready is stopped, and the old one keeps serving. The same version is tried again after an
  hour, or at once after `sudo rm /mnt/quark-data/config/failed-version`.
- `/mnt/quark-data/config/live-slot` records which slot is live, and `quark-<port>.version` beside it the version of each
  slot. The updater makes systemd match them on every run, and at boot.

The [Watch Quark update](../../.github/workflows/watch-quark-update.yml) workflow runs on every version bump. It sends
requests to the public hostname until the new version is live, and fails if any request fails or the version never
arrives.

To see what happened, run `journalctl -u quark-update` on the Droplet, or `journalctl -u quark@8080` for one slot.

Limits:

- Quark promises only that one release can run on the database of the next. If the pin jumps over releases, the old
  version may show errors for the seconds between the new one's migration and the switch. The timer normally takes every
  release, so this matters only when the Droplet was off or the pin was held back.
- With `database_backend = "sqlite"` the old slot stops first, because SQLite allows one server. Caddy holds requests for
  up to 30 seconds meanwhile.
- Multi-instance mode turns off Quark's remote access, USB storage, host controls and casting. A Droplet uses none of
  them.
- Changing the setup script or `files/quark-update.bash` replaces the Droplet, which is an outage.

`make check/quark-update` tests the updater without Docker or a Droplet.

## Differences from Azure

- **x86_64 only**: DigitalOcean does not offer ARM64 Droplets, so both hosts run `ubuntu-24-04-x64` (`amd64`).
- **Block Storage for durable state**: Both `quark-instance` and `headscale` store durable state on `prevent_destroy`
  Block Storage volumes and bind static `prevent_destroy` Reserved IPs, so Droplet replacements preserve state and IPs.
- **No native Key Vault**: `quark.env` is written by cloud-init onto the persistent Block Storage volume (`user_data` is
  marked sensitive in Terraform plans), while `provisioning-household.key` is generated on the host.
- **PostgreSQL extensions**: DigitalOcean Managed PostgreSQL 17 supports `CREATE EXTENSION pg_trgm` and
  `CREATE EXTENSION unaccent` without an allow-list configuration resource.
- **Dual-publish release bucket**: `autobutler-quark-releases` mirrors `quarkrelease` with anonymous S3/Spaces read and
  list access so `autobutler-org/quark` can publish to both until everyone has upgraded (see `#148`).
