# `quark-instance` module

One public [quark](https://github.com/autobutler-org/quark) server on Azure Container Instances, behind Caddy for
TLS, with its files on an Azure Files share. Optionally, its database on an Azure Database for PostgreSQL flexible
server instead of SQLite on that share.

Apply happens from `main` via CI. Do not apply this module from a laptop.

## What the module produces

- A container group running the released quark image and Caddy. Only Caddy's 80 and 443 are public. Every change to
  a container replaces the group, so a version bump is a short outage and a new public IP; the hostname is a CNAME
  to the group's stable Azure FQDN, which survives it.
- A storage account with two shares: `quark`, mounted at `/var/lib/quark`, and `caddy`, Caddy's certificates.
- With `postgres_enabled`:
  - a PostgreSQL 17 flexible server, `B_Standard_B1ms`, 32 GiB, 7-day backups, no HA, with a `quark` database and
    `pg_trgm` and `unaccent` allow-listed in `azure.extensions`;
  - a Key Vault holding one secret, `quark-database-url`: quark's whole PostgreSQL URL, password included;
  - a user-assigned identity with Get on that vault's secrets.

The admin password is generated during the apply and written only to write-only arguments, the server's and the
secret's. It is in no variable, plan or state. To rotate it, bump `postgres_password_version` in `main.tf`.

## Two switches

`postgres_enabled` creates the server, the vault and the identity, and touches nothing that is running.
`database_backend` is what moves quark: at `"postgres"`, the container group gets the identity, a `db-url` container
that fetches the URL from the vault into a shared `empty_dir`, and a wrapper on the quark container that exports it
as `QUARK_DATABASE_URL` and sets `QUARK_DB_BACKEND=postgres`. `"postgres"` without `postgres_enabled` fails
validation.

They are two switches so the server exists, empty, before anything points at it: quark's move tool needs an empty
target, and an instance started against it first would not leave it empty.

### Why the URL is fetched at start

Quark reads its PostgreSQL URL only from `QUARK_DATABASE_URL`. An ACI environment variable, including a secure one,
is stored in Terraform state, which this repo keeps secrets out of. So the URL lives in the vault, and the container
group reads it with its managed identity when it starts.

The fetch runs in a sidecar, not an init container. ACI does not give init containers the group's managed identities.
The quark image cannot fetch it either: it has no curl, and Key Vault is HTTPS only. The sidecar keeps running,
asleep, after writing the file, because under `restart_policy = "Always"` a container that exits is restarted.

### Firewall

The group's public IP changes on every replacement, so the server cannot admit it by address. It admits all of Azure
with the `0.0.0.0` rule, other tenants included; TLS and the password are what keep them out. VNet injection would
remove that exposure, but it would also take away the public IP Caddy serves on.

`postgres_extra_allowed_ips` adds one rule per address, for a person's temporary access. Keep it empty in `main`.

## Moving the database from SQLite

A one-time move, done by a person. It needs a stopped instance, so plan for downtime.

1. Merge the change that sets `postgres_enabled = true` with `database_backend = "sqlite"`, and let CI apply it.
   Check that the server, the vault and the secret exist:

   ```bash
   make init && make output | grep quark_instance_
   az keyvault secret list --vault-name kv-autobutler-quark --query "[].name" -o tsv
   ```

2. Stop the instance, so nothing writes to the SQLite file while it is copied and moved:

   ```bash
   az container stop --resource-group quark-instance --name quark-instance
   ```

3. Download `data/quark.db` from the `quark` share (`az storage file download`), and make sure it is at the schema of
   the quark release the instance runs: `quark move-to-postgres` refuses a database at any other schema. If the
   instance stopped partway through a migration, start that same release locally once on SQLite against the copy, let
   it finish migrating, and stop it.

4. Give yourself access. Read the secret with a hand-made access policy, and open the firewall to your address,
   either with `postgres_extra_allowed_ips` in a short-lived pull request, or with a temporary rule from the CLI:

   ```bash
   ME="$(az ad signed-in-user show --query userPrincipalName -o tsv)"
   az keyvault set-policy --name kv-autobutler-quark --upn "$ME" --secret-permissions get
   az postgres flexible-server firewall-rule create --resource-group quark-instance --name psql-autobutler-quark \
     --rule-name operator-move --start-ip-address "$(curl -s https://api.ipify.org)"
   ```

   A rule created from the CLI is not in state, so terraform leaves it alone; remove it yourself in step 7.

5. Fetch the URL and move the data, with the same quark release:

   ```bash
   URL="$(az keyvault secret show --vault-name kv-autobutler-quark --name quark-database-url \
     --query value -o tsv)"
   quark move-to-postgres --sqlite /path/to/copy/quark.db --database-url "$URL"
   unset URL
   ```

   The target must be empty. The move is one transaction, so a failed run leaves PostgreSQL as it was and can simply
   be rerun; `docs/architecture/postgres-move.md` in the quark repo has the details.

6. Merge a change setting `database_backend = "postgres"`. CI replaces the container group with one that reads the
   URL from the vault.

7. Remove your access:

   ```bash
   az postgres flexible-server firewall-rule delete --resource-group quark-instance --name psql-autobutler-quark \
     --rule-name operator-move --yes
   ME="$(az ad signed-in-user show --query userPrincipalName -o tsv)"
   az keyvault delete-policy --name kv-autobutler-quark --upn "$ME"
   ```

   Or empty `postgres_extra_allowed_ips` again, if you used it.

8. Verify. Every container should be running, quark's log should show a clean start, and the instance should serve
   your existing files and accounts:

   ```bash
   az container show --resource-group quark-instance --name quark-instance \
     --query "containers[].{name:name, state:instanceView.currentState.state}" -o table
   az container logs --resource-group quark-instance --name quark-instance --container-name quark
   az container logs --resource-group quark-instance --name quark-instance --container-name db-url
   ```

   A quark container exiting with "no database URL" means the `db-url` container never wrote it; its log says why,
   usually an access policy or an identity that is not yet attached.

Keep the SQLite file on the share until the instance has run on PostgreSQL for a while. The move never modifies it, so
it is the way back: set `database_backend = "sqlite"` again. Anything written since the move stays in PostgreSQL and
is not carried back.

## Known limitation: SQLite on Azure Files

The database moved off the share because SQLite on Azure Files, as ACI mounts it, corrupted it. Files on the share
are not affected.

### What SQLite relies on

SQLite gets correctness from two things the filesystem provides:

- **POSIX advisory byte-range locks** (`fcntl`), which keep it to one writer at a time.
- **`fsync` ordering** in its rollback journal. A commit writes and syncs the journal, overwrites and syncs the
  database pages, then deletes the journal. A journal left behind is "hot", and the next open uses it to roll back the
  interrupted commit.

### What Azure Files under ACI provides

ACI mounts the share with the Linux CIFS client over SMB 3. Azure Files has no SMB Unix extensions, so POSIX locks
are translated to SMB's mandatory, per-handle byte-range locks, or, depending on mount options ACI does not expose,
enforced only on the client. Client write caching under SMB leases and oplocks means the order in which writes reach
the server is not something SQLite can rely on `fsync` for.

A container group replacement, which every version bump is, can land on a new host while the old SMB session's
handles and locks are still held by the server until they time out.

SQLite's own documentation singles out network filesystems as the main cause of broken locking and corrupt databases.

### What happened

Observed in December 2026:

- A copy taken on 2026-12-05 had the database dirty at migration 59.
- The upgrade to v0.69.0 on 2026-12-11 (UTC) left it dirty again, at migration 63.

`PRAGMA integrity_check` reported freelist and b-tree pages referenced twice, and "database disk image is malformed".
That is the signature of concurrent writers or commit writes reaching disk out of order, not of media bit rot. Each
upgrade stopped partway through a migration, the next start could not recover, and the container crash-looped,
exiting 1 on the dirty schema.

### What is not known

Which mechanism did it, locking, flush ordering or stale sessions, is not determined. ACI exposes neither the mount
options nor the server's lock state, so there is nothing to tune with any confidence. That is why the fix is to move
the database to PostgreSQL rather than change the mount.

Whole-file reads and writes, which is what quark does with the files it stores, are fine on the share. Only SQLite's
page-level, lock-coordinated writes are at risk.

Tracking: [autobutler-org/iac#40](https://github.com/autobutler-org/iac/issues/40) (the cutover off ACI and SQLite),
[autobutler-org/quark#4608](https://github.com/autobutler-org/quark/issues/4608) and
[autobutler-org/quark#4609](https://github.com/autobutler-org/quark/issues/4609) (PostgreSQL only).
