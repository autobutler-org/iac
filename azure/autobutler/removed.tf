# The clusters these releases ran on are destroyed by iac#165, so forget them rather than
# call a cluster API that is going away. Delete this file once that has applied.
removed {
  from = helm_release.external_secrets

  lifecycle {
    destroy = false
  }
}

removed {
  from = helm_release.argo_cd

  lifecycle {
    destroy = false
  }
}

removed {
  from = helm_release.argocd_bootstrap

  lifecycle {
    destroy = false
  }
}

removed {
  from = helm_release.factory_external_secrets

  lifecycle {
    destroy = false
  }
}

removed {
  from = helm_release.factory_bootstrap

  lifecycle {
    destroy = false
  }
}
