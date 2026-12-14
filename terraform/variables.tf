variable "region" {
  description = "AWS region."
  type        = string
  default     = "eu-central-1"
}

variable "cluster_name" {
  description = "EKS cluster name, also used as a prefix for other resources."
  type        = string
  default     = "portfolio-eks"
}

variable "kubernetes_version" {
  description = "EKS Kubernetes version. Use one that EKS currently supports."
  type        = string
  default     = "1.33"
}

variable "vpc_cidr" {
  type    = string
  default = "10.0.0.0/16"
}

variable "node_instance_types" {
  type    = list(string)
  default = ["t3.medium", "t3a.medium"]
}

variable "node_capacity_type" {
  description = "SPOT is cheaper but nodes can be reclaimed. Use ON_DEMAND for a steadier demo."
  type        = string
  default     = "SPOT"
}

variable "node_min_size" {
  type    = number
  default = 2
}

variable "node_desired_size" {
  type    = number
  default = 2
}

variable "node_max_size" {
  type    = number
  default = 3
}

variable "cluster_endpoint_public_access_cidrs" {
  description = "Who can reach the public Kubernetes API. Restrict this to your own IP, for example [\"203.0.113.7/32\"]."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "extra_admin_principal_arns" {
  description = "IAM roles or users that get cluster-admin. Add yours if the cluster was created by the GitHub Actions role."
  type        = list(string)
  default     = []
}

variable "argocd_chart_version" {
  description = "argo-cd Helm chart version. null installs the latest. Pin it after the first successful apply."
  type        = string
  default     = null
}
