# The Errand pilot: a small DOKS cluster that runs GitHub Actions jobs. See ERRAND.md for
# the install steps, the cost and how to tear it down.
#
# max_nodes on each runner pool is the spending limit, so raising it raises the bill. ERRAND.md
# has the worst case.
locals {
  errand_pilot_ends = "2027-01-31T00:00:00Z"
}

# Warns on every plan after the end date. It does not destroy anything by itself.
check "errand_pilot_end_date" {
  assert {
    condition     = timecmp(plantimestamp(), local.errand_pilot_ends) < 0
    error_message = "The Errand pilot ended on ${local.errand_pilot_ends} and is still being billed. Tear it down as ERRAND.md describes, or record a decision to keep it and move the date."
  }
}

data "digitalocean_kubernetes_versions" "errand" {
  version_prefix = "1.36."
}

resource "digitalocean_kubernetes_cluster" "errand" {
  name    = "errand-pilot"
  region  = var.region
  version = data.digitalocean_kubernetes_versions.errand.latest_version
  tags    = local.tags

  # On by default from 1.36, at $40 a month, and it cannot be turned off later.
  ha = false

  # Load balancers and volumes made from inside the cluster go when it goes.
  destroy_all_associated_resources = true

  # Keeps the cluster's admin credentials out of Terraform state.
  skip_kube_config = true

  # Runs the ARC controller, the listeners and the OpenTelemetry Collector.
  node_pool {
    name       = "system"
    size       = "s-2vcpu-4gb"
    node_count = 1
    tags       = local.tags
  }

  lifecycle {
    # Upgrades are a decision, not a side effect of a new DOKS patch release.
    ignore_changes = [version]
  }
}

resource "digitalocean_kubernetes_node_pool" "errand_runners" {
  cluster_id = digitalocean_kubernetes_cluster.errand.id
  name       = "runners"
  size       = "s-4vcpu-8gb"
  auto_scale = true
  min_nodes  = 0
  max_nodes  = 1
  tags       = local.tags

  labels = {
    "errand.autobutler.org/runner" = "true"
  }

  # Only runner pods tolerate this, so nothing else keeps the node alive.
  taint {
    key    = "errand.autobutler.org/runner"
    value  = "true"
    effect = "NoSchedule"
  }
}

# 16 GB runners for Quark's own CI, the size GitHub's hosted runners have. One job per node.
resource "digitalocean_kubernetes_node_pool" "errand_quark" {
  cluster_id = digitalocean_kubernetes_cluster.errand.id
  name       = "quark"
  size       = "s-8vcpu-16gb-amd"
  auto_scale = true
  min_nodes  = 0
  # The team may have 25 Droplets. Four are the system node, the small runner and Quark's own two.
  max_nodes = 15
  tags      = local.tags

  labels = {
    "errand.autobutler.org/quark" = "true"
  }

  taint {
    key    = "errand.autobutler.org/quark"
    value  = "true"
    effect = "NoSchedule"
  }
}
