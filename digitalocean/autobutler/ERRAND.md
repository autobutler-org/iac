# Errand pilot

A small DigitalOcean Kubernetes cluster that runs GitHub Actions jobs through
[Errand](https://github.com/autobutler-org/errand). It exists to test releases and run one pilot job. Quark's CI
stays on GitHub-hosted runners.

**The pilot ends on 2027-01-31.** Every plan after that date prints a warning until the cluster is gone or the date
in `errand.tf` is moved.

## Cost

Checked on 2026-12-25 against DigitalOcean's [Droplet](https://www.digitalocean.com/pricing/droplets) and
[Kubernetes](https://docs.digitalocean.com/products/kubernetes/details/pricing/) prices. Nodes are billed by the
second for at most 672 hours a month.

| Item | Rate | No jobs | Worst case |
| --- | --- | --- | --- |
| Control plane, `ha = false` | Free | $0 | $0 |
| System node, `s-2vcpu-4gb`, always on | $0.03571 an hour | $24 | $24 |
| Runner node, `s-4vcpu-8gb`, 0 to 1 | $0.07143 an hour | $0 | $48 |
| Quark runner nodes, `s-8vcpu-16gb-amd`, 0 to 15 | $0.16667 an hour each | $0 | $1,680 |
| **Month** | | **$24** | **$1,752** |

The worst case needs every node busy all month. `max_nodes` is what holds the limit. Nodes also count toward the
team's Droplet limit, 25 on 2026-12-26. Outbound traffic past the included allowance is $0.01 per GiB. A load balancer
or volume would add to this, and nothing here creates one.

These are shared vCPUs. The dedicated 4 vCPU node (`c-4`) is $84 a month by itself, which breaks the limit. If the
pilot is slower than hosted runners, check this first.

## Install

You need `kubectl`, `helm`, and `doctl` signed in to the account.

1. Use the organization's existing GitHub App `autobutler-errand`: app ID `5535744`, installation ID `176747827`. It
   can only manage self-hosted runners and read Actions. You need one of its private keys, which can be created in the
   App's settings.
2. In **Actions, Runner groups**, make sure the group `errand` exists and allows only the repositories you choose.
   A job here can take over its node, so do not add a repository whose fork pull requests run without approval.
3. Create the Secret, which never goes in Terraform or git:

   ```bash
   doctl kubernetes cluster kubeconfig save errand-pilot
   kubectl create namespace errand
   kubectl -n errand create secret generic github-app \
     --from-literal=github_app_id=5535744 \
     --from-literal=github_app_installation_id=176747827 \
     --from-file=github_app_private_key=<downloaded .pem file>
   ```

4. Install the chart. The Errand workflow does this for every later change to `errand-values.yaml`. Until Errand 0.3.0
   is out, the chart comes from the commit in `CHART_REF` in that workflow:

   ```bash
   git clone https://github.com/autobutler-org/errand /tmp/errand
   git -C /tmp/errand checkout <CHART_REF>
   helm dependency build /tmp/errand/charts/errand
   helm upgrade --install errand /tmp/errand/charts/errand \
     -n errand -f digitalocean/autobutler/errand-values.yaml
   ```

5. Run a job with `runs-on: errand-x64`. The first one waits for a node to start; record how long that takes.

## Cache on the nodes

Quark's runners mount a directory of their node at `/cache`. Jobs on the same node share it, and it goes when the node
does. A job uses it for Go like this, together with `cache: false` on `actions/setup-go`:

```yaml
env:
  GOCACHE: /cache/go-build
  GOMODCACHE: /cache/go-mod
```

A new node's directory is empty, and its first jobs compile everything. The step `fill-cache` can copy what earlier runs
left behind into it before they start. It reads links to the archives, one per line, from the Secret `cache-links`:

```bash
kubectl -n errand create secret generic cache-links --from-file=links=links.txt
```

An archive is a tar file, compressed with `zstd`, that holds directories of `/cache`. List every folder before its files
(`tar --no-recursion`), because jobs cannot write to folders that `tar` has to make itself. Without the Secret, or when a
download fails, the directory stays empty. Pull requests write to these caches, so their archives must not go to runners
for releases either.

## Telemetry

Metrics go to Grafana Cloud over OTLP. The Secret `otlp` holds the token, and is made by hand:

```bash
kubectl -n errand create secret generic otlp --from-literal=header-value='Basic <base64 of instance ID:token>'
```

In the Grafana Cloud portal, the stack's **OpenTelemetry** page creates the token and shows this value. To replace the
token, delete the Secret, create it again, and run `kubectl -n errand rollout restart deployment errand-collector`.

## Check the idle state

With no jobs, `kubectl get nodes` should show only the system node.

## See what is running

Run the [Errand workflow](https://github.com/autobutler-org/iac/actions/workflows/errand.yml) by hand. It applies the
values again, which changes nothing if they are current, and prints the nodes, pods, recent events and Droplet limit.

## Tear down

1. `helm uninstall errand -n errand`, while the cluster is still up, so the runners leave GitHub.
2. Delete `errand.tf`, `errand-values.yaml` and this file in a pull request. Merging it destroys the cluster.
3. Delete the App's private key, and revoke the OTLP token if there is one.
