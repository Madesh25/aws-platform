output "state_bucket" {
  value = aws_s3_bucket.state.id
}

output "github_actions_role_arn" {
  description = "Put this in the GitHub environment secret AWS_ROLE_ARN."
  value       = aws_iam_role.github_actions.arn
}

output "account_id" {
  value = data.aws_caller_identity.current.account_id
}
