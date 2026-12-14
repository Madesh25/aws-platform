# Argo CD is installed by Terraform. Everything after that (monitoring, demo workload)
# is delivered by Argo CD from the gitops/ folder: apply gitops/root-app.yaml once.
resource "helm_release" "argocd" {
  name             = "argocd"
  namespace        = "argocd"
  create_namespace = true
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  version          = var.argocd_chart_version

  values = [
    yamlencode({
      dex           = { enabled = false }
      notifications = { enabled = false }
      server        = { service = { type = "ClusterIP" } }
    })
  ]

  # Waits for the whole EKS module, including the node group.
  depends_on = [module.eks]
}
