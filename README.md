# iac

Azure infrastructure for autobutler-org, as Terraform against the `azurerm` provider, plus
the source of the one service that infrastructure builds itself: `provisioning/`.

`AGENTS.md` is the rules and commands. This file is the reasoning.

## Layout

```text
azure/<subscription>/     one Azure subscription, one root module, one state file
digitalocean/autobutler/  parallel DigitalOcean root module (Quark resources only)
digitalocean/modules/     shared DigitalOcean modules, referenced with a relative source
modules/<name>/           shared Azure modules, referenced with a relative source
bootstrap/                Bicep for the terraform state backend, and the CI identity script
provisioning/             the headscale VM's provisioning service, a standalone Go module
.github/workflows/        check on PRs, plan on PRs, apply on push to main
```

**Every directory under `azure/` is an Azure subscription.** `azure/autobutler/` is the
root module for the `autobutler` subscription, and the only one today.

That rule is load-bearing rather than cosmetic. The Makefile turns the directory name into
`ARM_SUBSCRIPTION_ID`, which the `azurerm` provider reads natively, so the path is the
single thing deciding which subscription gets touched. No subscription GUID has to be kept
in sync across root modules, and a configuration under `azure/autobutler/` cannot quietly
apply somewhere else. It is also why `modules/` sits at the repo root: a non-subscription
directory under `azure/` would break the mapping.

## State lives in one place, on purpose

Every root module writes state to the `tfstate` container of the `stautobutlertfstate`
storage account in the `autobutler` subscription, one blob per root module.

A Terraform backend resolves its storage account independently of the provider's
subscription. So a future `azure/<other>/` root module deploying into a different
subscription still records its state alongside everything else, without a second bootstrap
and without anyone having to remember where a given stack's state went. The subscription is
written out as a literal in each `backend.tf` because a backend block cannot take variables
— and because it should *not* follow the target subscription.

The state account has no access keys: `allowSharedKeyAccess` is `false`. Access is Entra ID
RBAC, which is why each backend block sets `use_azuread_auth = true` and omits
`resource_group_name` — that argument exists only to drive the account-key lookup this
makes impossible. Locking is a native blob lease, so there is no lock table to run.

`bootstrap/` is Bicep and not Terraform for the obvious reason: a backend has to exist
before Terraform has anywhere to record that it built one. See `bootstrap/README.md`.

## Getting started

Prerequisites:

```bash
brew install terraform tflint azure-cli
az login
```

`az bicep` is installed on demand by the Azure CLI. `make` reports any missing tool with
the command that installs it.

On macOS use `gmake`: the Makefile needs GNU Make 3.82+ for `.ONESHELL:`, and `/usr/bin/make`
is 3.81. The Makefile checks this and says so rather than failing with a shell syntax error.

First time in a fresh subscription — create the state backend, then the CI identity:

```bash
make bootstrap/whatif                 # preview
make bootstrap                        # create the state storage account
./bootstrap/github-oidc.bash create   # create the GitHub Actions identity
```

Both are idempotent. See `bootstrap/README.md`.

Then:

```bash
make                    # help
make subscriptions      # what SUBSCRIPTION= accepts
make init
make plan
make check              # format + lint + bicep + validate
```

`SUBSCRIPTION` defaults to `autobutler`, so the commands above need no arguments today.
Pass it explicitly once there is more than one: `make plan SUBSCRIPTION=autobutler`.

## CI

`check.yml` runs formatting, linting and validation on every PR, and deliberately needs no
Azure credentials at all — `make check/validate` inits with `-backend=false`, so it reads
provider schemas and nothing else. That keeps the basic signal working regardless of
whether a run has an Azure identity.

`plan.yml` runs a real plan on a PR and writes the readable plan into the job summary.
`apply.yml` runs on push to `main`, plans and applies that planfile in the same job — so
what gets applied is provably what was planned for the commit being applied, and the
planfile, which embeds a snapshot of state, never leaves the runner. It is never uploaded
as an artifact: those are downloadable by any signed-in GitHub user in a public repo.

Authentication is OIDC; there is no client secret. `bootstrap/github-oidc.bash` creates the
app registration and federated credentials, and prints the three repository variables to
set.

`codeql.yml` is a deliberately narrow fourth workflow. CodeQL supports neither Terraform nor
Bicep — the analysers do not exist — so the only thing in this repository it can read is the
workflow files themselves, scanned as the `actions` language. That is worth having: a
`${{ ... }}` expression interpolated into a `run:` block is a shell injection, and `plan.yml`
builds its job summary out of exactly that shape. It is not worth dressing up. Listing
languages the repository has no code in would turn the security tab green over an analysis
of nothing, which is a worse outcome than no scan at all, because it looks like coverage.
The Terraform is covered by `tflint` with the `azurerm` ruleset in `check.yml`.

Renovate keeps the things here that go stale current: the action versions the workflows
pin, the `azurerm` provider constraint, the Markdown linter, and the quark image the public
instance runs. The daily, grouped policy is shared across the org in
[autobutler-org/renovate-config](https://github.com/autobutler-org/renovate-config);
`renovate.json` here adds the quark image and auto-merges its bumps, so a new quark release
deploys on its own. Renovate replaced Dependabot because Dependabot cannot track an image
tag held in a Terraform variable. Renovate's runs and logs are on the
[Mend dashboard](https://developer.mend.io/github/autobutler-org). The one thing to watch on a provider bump is the lock
file — see AGENTS.md, "Dependency updates" — because Renovate regenerates it, and a lock
covering fewer than the four platforms this repo commits passes CI anyway.

## Adding a subscription

1. `mkdir azure/<name>/`, where `<name>` matches the subscription as `az account list`
   shows it. The name is how the Makefile resolves `ARM_SUBSCRIPTION_ID`, so it has to
   match exactly.
2. Copy `azure/autobutler/backend.tf` and change `key` to `azure/<name>.tfstate`. Leave
   `subscription_id` and `tenant_id` pointing at the state account — they identify where
   state goes, not where resources go.
3. Copy `providers.tf` unchanged, and write `main.tf` with the locals for that subscription.
4. `make init SUBSCRIPTION=<name>` then `make lock SUBSCRIPTION=<name>`.

## Adding a shared module

`modules/<name>/`, with `storage.tf` / `network.tf` / etc. per resource type,
`variables.tf`, `outputs.tf`, and a `main.tf` holding the module's `terraform` block. Call
it from a root module with a relative `source`. Constraints in a module are floors
(`>= 5.0`); the root module pins.

## What is here now

`modules/quark/` — release artifact hosting for the
[quark](https://github.com/autobutler-org/quark) client: a resource group, the
`quarkrelease` storage account, and the `releases` container.

The account and container are **anonymously readable, deliberately**. Quark's self-update
path builds an `azblob` client with `NewClientWithNoCredential` and lists the container by
prefix, so public container-level access is the transport, not an oversight. The comment in
`modules/quark/storage.tf` spells this out; read it before tightening anything there,
because the failure mode is every installed client in the field silently losing the ability
to update, with nothing in this repo failing.

These resources predate this repo. They were adopted through `import` blocks rather than
created, and that adoption is done — state holds all three and `make plan` is clean. The
`import` blocks have been removed; see "Adopting an existing resource" for the loop to
follow next time.

### Provisioning service

`provisioning/` is the one Go module here: the service on the headscale VM that mints
pre-auth keys for Quarks (`modules/headscale/README.md` has its contract). It lived in
quark as `cmd/provisioning/` until autobutler-org/quark#4610. It imports nothing from
quark, ships in no quark release, and the only thing that deploys it is the headscale
module, whose setup script clones a repository and compiles it on the VM. Keeping the
source beside that module means a change to the service and a change to how it runs are
one pull request, and quark's `cmd/` holds only the binary quark ships.

`check.yml` builds and tests it with `make check/go`. CodeQL still scans only `actions`;
adding Go there is a separate decision, not a side effect of the move.

### GoatCounter

`modules/goatcounter/` is the org's own page view counter, at `goatcounter.cloud.autobutler.org`. autobutler.org and
quark.autobutler.org send their cookieless beacon there instead of to goatcounter.com, so no visitor data leaves
our infrastructure. It is one small Arm VM, like headscale, with GoatCounter serving its own TLS, SQLite on the
OS disk, and a daily backup to a private blob container. The admin password is generated on the VM, never in
terraform. `modules/goatcounter/README.md` has the login, restore and upgrade steps.

### CI cluster

`modules/ci-cluster/` is AutoButler's own CI, not the ten-node product sketch. Terraform
owns the cluster, the registry, the cache account, the identities, and the Key Vault.
Argo CD owns the runner chart, and the chart is not in this repo. Other people install
that chart without this repo's state.

The cluster is the Free tier. The research cost table used AKS Standard for a ten-node
always-on sketch. This install does not need that uptime SLA. One `Standard_D2s_v6`
system node stays up, and it does not run jobs. The Arm runner pool starts at 2 nodes
and can grow to 100. The x64 runner pool starts empty and can grow to the same ceiling.

`argo.errand.cloud.autobutler.org` is an alias A record for a static public IP reserved
in the cluster resource group. The Argo Service attaches that address. Runners still
dial out to GitHub. The registry and the cache have their own Azure hostnames.

Before the first apply, someone who can assign roles has to re-run
`./bootstrap/github-oidc.bash create`. The GitHub Actions identity is a Contributor, and
Contributor cannot write role assignments. The script adds Role Based Access Control
Administrator on the subscription, constrained to the five built-in roles this cluster
assigns. Without that re-run the apply fails on the first role assignment. Apply happens
from `main` via CI. Do not apply this from a laptop.

Argo CD lives in the next layer, `azure/autobutler/ci-gitops.tf`, not in the cluster
module. Terraform installs Argo CD and External Secrets once. Argo applies what is under
`gitops/autobutler/apps`. The runner chart is still not in this repo. Argo's server attaches the public IP
reserved with the cluster, which `argo.errand.cloud.autobutler.org` already names.

### DigitalOcean (parallel Quark stack)

`digitalocean/autobutler/` is a parallel root module that deploys `quark-instance`, `quark-headscale`, and the
`autobutler.org` DigitalOcean DNS domain while leaving `azure/autobutler/` untouched. State stays in
`stautobutlertfstate` (`key = "digitalocean/autobutler.tfstate"`) and `quarkrelease` stays on Azure for now, so only
`DIGITALOCEAN_TOKEN` plus the existing Azure login/OIDC are required. `factory`, `schmeide`, `ci-cluster` (Errand),
and `goatcounter` are omitted there for now. See `digitalocean/autobutler/README.md` for auth, GitHub Actions token
vs. OAuth guidance, and the Headscale state-copy steps required before DNS cutover.

### Factory

`modules/factory/` is the infrastructure for the
[factory](https://github.com/autobutler-org/factory) MVP: its own AKS cluster, a PostgreSQL
flexible server with the `factory` and `substrate` databases, a Key Vault, managed
Prometheus with Azure Managed Grafana, a private container for Agent Substrate snapshots,
and `factory.cloud.autobutler.org`. Agent workers are Kubernetes Jobs in
`factory-workers` on a tainted Arm pool; Substrate may come later. It is a
cluster of its own, not a node pool in `autobutler-ci`, because agent sessions run
unreviewed code and should not share a control plane with the CI credentials.

The cluster runs Kubernetes 1.37, ahead of CI, so Substrate stays possible: it needs APIs
that 1.36 serves only as beta. PostgreSQL is in `eastus2` because flexible server provisioning is
restricted in `eastus` for this subscription; its firewall admits the cluster's one
static egress address. The admin password is an ephemeral value written only to
write-only arguments, so it is in no plan and no state.

`azure/autobutler/factory-gitops.tf` installs External Secrets and the `factory` and
`factory-workers` namespaces. Grafana's reader role and the apply identity's Grafana
Admin role are two more roles in `bootstrap/github-oidc.bash`'s condition, so re-run its
`create` before the first apply. There is no Argo CD here: autobutler-org/factory deploys its own chart with
the federated deploy identity. `modules/factory/README.md` has the kubeconfig steps, the
database roles and URLs a person creates after the first apply, and what the chart
consumes.
