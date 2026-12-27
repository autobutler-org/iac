# Larder pilot

One [Larder](https://github.com/autobutler-org/larder) server on the [Errand pilot](ERRAND.md)'s cluster. It caches
npm, Go and Dart packages and Docker images for the jobs of Errand's runners, so that load tests can measure what a
cache nearby changes. It ends with the Errand pilot.

- **Only the cluster can use it.** There is no load balancer. The cluster's DNS answers `larder.autobutler.org` with
  Larder's Service, and the name does not exist outside.
- **It holds only a cache.** Losing the database, the bucket or a key costs one slow run. There are no backups.
- **It refuses nothing.** The minimum age is in `observe` mode.
- **Jobs have to ask for it.** Runners have a token for it in `/var/run/larder/token`, and a workflow opts in as below.

## Cost

Checked on 2026-12-27.

| Item | Month |
| --- | --- |
| Larder and Postgres, on the system node Errand already has | $0 |
| Postgres volume, 5 GiB at $0.10 a GiB | $0.50 |
| Spaces bucket, at most 50 GiB of the 250 GiB in the subscription we already pay for | $0 |

Traffic between the cluster and the bucket stays in `nyc3`.

## What it changes

[One job](https://github.com/autobutler-org/quark/actions/runs/52188152942) downloaded Quark's packages from the public
registries and through Larder in turn on 2026-12-27, each time with an empty cache. Median seconds:

| | Public registry | Larder | Larder, first time |
| --- | --- | --- | --- |
| `npm ci` | 34.4 | 33.6 | 40.0 |
| `go mod download` | 6.2 | 8.6 | 27.9 |
| `flutter pub get` | 21.5 | 18.7 | 24.5 |
| `docker pull postgres:19` | 5.4 | 5.4 | 7.8 |

It makes Quark's jobs no faster, so their workflows do not use it. `npm ci` takes 31 seconds even with every package
already on disk. [larder#45](https://github.com/autobutler-org/larder/issues/45) is about the Go modules.

## Install

You need `kubectl`, `docker`, the cluster's kubeconfig, and `DIGITALOCEAN_TOKEN` in the environment. The commands
print no secret. Terraform makes the bucket from `larder.tf`. Merge and apply that first, because DigitalOcean refuses a
key for a bucket that does not exist (`invalid grant`).

```bash
umask 077; mkdir larder-secrets; cd larder-secrets
kubectl create namespace larder

# The root key, and a password for Postgres.
docker run --rm --user "$(id -u):$(id -g)" --volume "$PWD:/out" ghcr.io/autobutler-org/larder:0.1.0 \
  key generate --out /out/root.key
openssl rand -hex 24 | tr -d '\n' > password
echo "postgres://larder:$(cat password)@postgres.larder.svc:5432/larder?sslmode=disable" > database-url
kubectl -n larder create secret generic postgres --from-file=password

# A Spaces key for this bucket alone.
curl -fsS -H "Authorization: Bearer $DIGITALOCEAN_TOKEN" https://api.digitalocean.com/v2/spaces/keys \
  --json '{"name": "larder-pilot", "grants": [{"bucket": "autobutler-larder-pilot", "permission": "readwrite"}]}' |
  jq -er '.key | "\(.access_key):\(.secret_key)"' > s3
kubectl -n larder create secret generic larder --from-file=root.key --from-file=database-url --from-file=s3

# The certificate. The DNS challenge needs no server.
echo "dns_digitalocean_token = $DIGITALOCEAN_TOKEN" > do.ini
docker run --rm --volume "$PWD:/work" certbot/dns-digitalocean certonly --non-interactive --agree-tos \
  --register-unsafely-without-email --dns-digitalocean --dns-digitalocean-credentials /work/do.ini \
  --dns-digitalocean-propagation-seconds 60 --config-dir /work/le --work-dir /work/w --logs-dir /work/l \
  --domain larder.autobutler.org
kubectl -n larder create secret tls larder-tls --cert=le/live/larder.autobutler.org/fullchain.pem \
  --key=le/live/larder.autobutler.org/privkey.pem

# Metrics go where Errand's go, with the same token.
kubectl -n errand get secret otlp -o jsonpath='{.data.header-value}' | base64 -d |
  sed 's/ /%20/; s/^/Authorization=/' | tr -d '\n' > OTEL_EXPORTER_OTLP_HEADERS
kubectl -n larder create secret generic otlp --from-file=OTEL_EXPORTER_OTLP_HEADERS

cd ..; rm -r larder-secrets
```

Then run the [Larder workflow](https://github.com/autobutler-org/iac/actions/workflows/larder.yml). It installs
Postgres and the chart, and runs `larder doctor`. It also runs after every change to `larder-values.yaml` or
`larder-cluster.yaml`. Go modules answer 503 for about 20 minutes after the first start, while Larder reads the Go index.

The certificate lasts 90 days, which is longer than the pilot. Nothing renews it: if the pilot is extended, make the
Secret `larder-tls` again.

When the Grafana token changes, replace the Secret `otlp` here too, and restart with
`kubectl -n larder rollout restart deployment/larder`.

## Use it in a workflow

In a job on one of Errand's runners, before anything installs packages:

```yaml
- name: Use larder
  run: |
    token="$(jq -n --rawfile token /var/run/larder/token '{token: ($token | rtrimstr("\n"))}' |
      curl -fsS -H 'Content-Type: application/json' -d @- https://larder.autobutler.org/auth/oidc | jq -er .token)"
    echo "::add-mask::$token"
    echo "machine larder.autobutler.org login errand password $token" >> ~/.netrc
    npm config set --location=user //larder.autobutler.org/npm/:_authToken "$token"
    docker login larder.autobutler.org --username errand --password-stdin <<< "$token"
    {
      echo "NPM_CONFIG_REGISTRY=https://larder.autobutler.org/npm/"
      echo "GOPROXY=https://larder.autobutler.org/go"
    } >> "$GITHUB_ENV"
```

Docker Hub's `postgres:19` is then `larder.autobutler.org/docker.io/library/postgres:19`.

Dart also needs a change to the job's copy of `pubspec.lock`; see
[Larder's documentation](https://github.com/autobutler-org/larder/blob/main/docs/configuration.md#dart-and-flutter-packages).

## Tear down

1. `helm uninstall larder -n larder`, `kubectl delete -f digitalocean/autobutler/larder-cluster.yaml`, and
   `kubectl delete namespace larder`, which also deletes the volume.
2. Delete `larder.tf`, `larder-values.yaml`, `larder-cluster.yaml`, the workflow and this file in a pull request, and
   the Larder parts of `errand-values.yaml`. Merging it deletes the bucket and what is in it.
3. Delete the Spaces key `larder-pilot`.
