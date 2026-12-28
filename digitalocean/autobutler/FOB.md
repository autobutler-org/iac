# Fob pilot

Two [Fob](https://github.com/autobutler-org/fob) servers on the [Errand pilot](ERRAND.md)'s cluster, with a Postgres of
their own. They are for testing Fob beside Errand and [Larder](LARDER.md). It ends with the Errand pilot.

**Made-up secrets only.** Nobody from outside has reviewed Fob yet
([fob#19](https://github.com/autobutler-org/fob/issues/19)), and there are no backups: if the volume is lost, so is
everything in it. `development: true` in `fob-values.yaml` is what allows a server without them.

- **Only Fob's own namespace can connect.** There is no load balancer and no DNS name. People come in through
  `kubectl port-forward`. Errand's runners cannot reach it yet: their network policy refuses it as well.
- **The servers keep nothing.** Everything is in Postgres. It is one pod, so Fob is down while that restarts.
- **Anyone who may read Secrets in the namespace `fob`, or run a pod there, has the root key.**

## Cost

Checked on 2026-12-28.

| Item | Month |
| --- | --- |
| Fob and Postgres, on the system node Errand already has | $0 |
| Postgres volume, 10 GiB at $0.10 a GiB | $1 |

## Install

You need `kubectl` with the cluster's kubeconfig, and OpenSSL 3. Run this in bash. The commands print no secret.

```bash
umask 077; mkdir fob-secrets; cd fob-secrets
kubectl create namespace fob

# An authority of our own, for Fob and for Postgres. Nothing renews the certificates.
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 90 -subj "/CN=fob pilot" \
  -keyout ca.key -out ca.crt
certificate() { # SECRET SUBJECT_ALT_NAMES
  openssl req -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -subj "/CN=$1" -addext "subjectAltName=$2" \
    -keyout "$1.key" -out "$1.csr"
  openssl x509 -req -in "$1.csr" -CA ca.crt -CAkey ca.key -days 90 -copy_extensions copy -out "$1.crt"
  kubectl -n fob create secret tls "$1" --cert "$1.crt" --key "$1.key"
}
certificate postgres-tls DNS:postgres.fob.svc
certificate fob-tls DNS:fob.fob.svc,DNS:localhost,IP:127.0.0.1
kubectl -n fob create configmap fob-ca --from-file ca.crt

# The root key, and the two roles in Postgres.
openssl rand 32 > root.key
kubectl -n fob create secret generic fob-root-key --from-file root.key
for role in owner server; do openssl rand -hex 24 | tr -d '\n' > "$role"; done
echo "CREATE ROLE fob_server LOGIN PASSWORD '$(cat server)';" > roles.sql
kubectl -n fob create secret generic postgres --from-file owner --from-file roles.sql
database() { # SECRET ROLE PASSWORD_FILE
  printf 'postgres://%s:%s@postgres.fob.svc:5432/fob?sslmode=verify-full&sslrootcert=/run/fob/database/ca.crt' \
    "$2" "$(cat "$3")" > url
  kubectl -n fob create secret generic "$1" --from-file url --from-file ca.crt
}
database fob-database fob_server server
database fob-owner-database fob owner

cd ..; rm -r fob-secrets
```

Then run the [Fob workflow](https://github.com/autobutler-org/iac/actions/workflows/fob.yml). It installs Postgres and
the chart, and runs `fob doctor`. It also runs after every change to `fob-values.yaml` or `fob-cluster.yaml`.

The certificates last 90 days, which is longer than the pilot.

## Use it

Install `fob` from [its release](https://github.com/autobutler-org/fob/blob/main/docs/linux.md#install-the-release), then:

```bash
kubectl -n fob get configmap fob-ca -o jsonpath='{.data.ca\.crt}' > fob-ca.crt
kubectl -n fob port-forward service/fob 8443:443 &
export FOB_SERVER=https://localhost:8443 FOB_CA_FILE="$PWD/fob-ca.crt"

kubectl -n fob exec deploy/fob -- fob admin bootstrap admin   # once: prints a code
fob login --setup admin                                       # asks for the code and a new password
```

To check it without a person's account, use a token of the cluster. In a directory with this `fob.yaml`:

```yaml
version: 1
project: smoke
environments: {dev: {}}
secrets: {greeting: {}}
```

```bash
export FOB_PROJECT=smoke
kubectl -n fob create token default --audience https://fob.fob.svc > token
fob login --issuer cluster --role smoke-test --token-file token
fob shape apply
echo hello | fob set greeting/dev
fob get greeting/dev
```

## Tear down

1. `helm uninstall fob -n fob`, `kubectl delete -f digitalocean/autobutler/fob-cluster.yaml`, and
   `kubectl delete namespace fob`, which also deletes the volume.
2. Delete `fob-values.yaml`, `fob-cluster.yaml`, the workflow and this file in a pull request.
