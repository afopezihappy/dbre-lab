output "state_bucket" { value = aws_s3_bucket.state.id }
output "state_kms_key_arn" { value = aws_kms_key.this["state"].arn }
output "data_kms_key_arn" { value = aws_kms_key.this["data"].arn }
output "deploy_role_arn" { value = aws_iam_role.deploy.arn }
output "readonly_role_arn" { value = aws_iam_role.readonly.arn }
