output "server_id" { value = aws_instance.server.id }
output "files_bucket" { value = aws_s3_bucket.files.id }
output "worker_role_arn" { value = aws_iam_role.this["worker"].arn }
