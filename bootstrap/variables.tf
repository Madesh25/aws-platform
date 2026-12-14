variable "region" {
  description = "AWS region for the state bucket."
  type        = string
  default     = "eu-central-1"
}

variable "state_bucket_name" {
  description = "Globally unique name for the Terraform state bucket."
  type        = string
}

variable "github_repo" {
  description = "GitHub repository allowed to assume the CI role, as OWNER/REPO."
  type        = string
}

variable "github_environment" {
  description = "GitHub Actions environment name the workflows run in."
  type        = string
  default     = "aws-lab"
}

variable "create_github_oidc_provider" {
  description = "Set to false if this AWS account already has the GitHub OIDC provider (only one is allowed per account)."
  type        = bool
  default     = true
}
