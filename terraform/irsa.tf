# IAM Roles for Service Accounts (IRSA): a pod gets AWS permissions through its
# Kubernetes service account, with no access keys stored anywhere.
#
# Demo: the pod "s3-reader" in namespace "demo" may list and read ONE bucket and nothing else.

locals {
  demo_namespace       = "demo"
  demo_service_account = "s3-reader"
}

resource "aws_s3_bucket" "demo" {
  bucket        = "${var.cluster_name}-demo-${data.aws_caller_identity.current.account_id}"
  force_destroy = true
}

resource "aws_s3_bucket_public_access_block" "demo" {
  bucket                  = aws_s3_bucket.demo.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "demo" {
  bucket = aws_s3_bucket.demo.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_object" "hello" {
  bucket  = aws_s3_bucket.demo.id
  key     = "hello.txt"
  content = "Read from a pod through an IAM role for service accounts.\n"
}

data "aws_iam_policy_document" "demo_assume" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [module.eks.oidc_provider_arn]
    }

    # Only this one service account can assume the role.
    condition {
      test     = "StringEquals"
      variable = "${module.eks.oidc_provider}:sub"
      values   = ["system:serviceaccount:${local.demo_namespace}:${local.demo_service_account}"]
    }

    condition {
      test     = "StringEquals"
      variable = "${module.eks.oidc_provider}:aud"
      values   = ["sts.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "demo_s3_reader" {
  name               = "${var.cluster_name}-demo-s3-reader"
  assume_role_policy = data.aws_iam_policy_document.demo_assume.json
}

data "aws_iam_policy_document" "demo_s3_read" {
  statement {
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.demo.arn]
  }

  statement {
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.demo.arn}/*"]
  }
}

resource "aws_iam_role_policy" "demo_s3_read" {
  name   = "read-demo-bucket"
  role   = aws_iam_role.demo_s3_reader.id
  policy = data.aws_iam_policy_document.demo_s3_read.json
}

# The namespace, service account and config are created here because they need Terraform outputs
# (role ARN, bucket name). The workload that uses them is deployed by Argo CD (gitops/demo).
resource "kubernetes_namespace" "demo" {
  metadata {
    name = local.demo_namespace
  }

  depends_on = [module.eks]
}

resource "kubernetes_service_account" "demo" {
  metadata {
    name      = local.demo_service_account
    namespace = kubernetes_namespace.demo.metadata[0].name

    annotations = {
      "eks.amazonaws.com/role-arn" = aws_iam_role.demo_s3_reader.arn
    }
  }
}

resource "kubernetes_config_map" "demo" {
  metadata {
    name      = "demo-config"
    namespace = kubernetes_namespace.demo.metadata[0].name
  }

  data = {
    BUCKET     = aws_s3_bucket.demo.id
    AWS_REGION = var.region
  }
}
