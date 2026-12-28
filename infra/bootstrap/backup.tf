# Stage 3: where backups live. One bucket in the lab region and a copy in a second region.
# Only the database servers can read or write the first bucket. No server can touch the copy.
provider "aws" {
  alias               = "copy"
  region              = var.backup_copy_region
  profile             = var.aws_profile
  allowed_account_ids = [var.account_id]
  default_tags { tags = local.tags }
}

variable "backup_copy_region" {
  type    = string
  default = "us-west-2"
}

locals {
  backup_arn = "arn:aws:s3:::${local.project}-backup-${random_id.bucket.hex}"
  copy_arn   = "${local.backup_arn}-copy"
}

# KMS keys stay in one region, so the copy needs its own.
resource "aws_kms_key" "copy" {
  provider                = aws.copy
  description             = "${local.project} backup copy"
  enable_key_rotation     = true
  deletion_window_in_days = 7
}

resource "aws_s3_bucket" "backup" {
  bucket = "${local.project}-backup-${random_id.bucket.hex}"
}

resource "aws_s3_bucket" "copy" {
  provider = aws.copy
  bucket   = "${local.project}-backup-${random_id.bucket.hex}-copy"
}

# Versioning is required for replication. It also keeps a deleted backup for 14 days.
resource "aws_s3_bucket_versioning" "backup" {
  bucket = aws_s3_bucket.backup.id
  versioning_configuration { status = "Enabled" }
}

resource "aws_s3_bucket_versioning" "copy" {
  provider = aws.copy
  bucket   = aws_s3_bucket.copy.id
  versioning_configuration { status = "Enabled" }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "backup" {
  bucket = aws_s3_bucket.backup.id
  rule {
    bucket_key_enabled = true
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.this["data"].arn
    }
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "copy" {
  provider = aws.copy
  bucket   = aws_s3_bucket.copy.id
  rule {
    bucket_key_enabled = true
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.copy.arn
    }
  }
}

resource "aws_s3_bucket_public_access_block" "backup" {
  bucket                  = aws_s3_bucket.backup.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_public_access_block" "copy" {
  provider                = aws.copy
  bucket                  = aws_s3_bucket.copy.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "backup" {
  bucket     = aws_s3_bucket.backup.id
  depends_on = [aws_s3_bucket_versioning.backup]
  rule {
    id     = "remove-deleted-files"
    status = "Enabled"
    filter {}
    noncurrent_version_expiration { noncurrent_days = 14 }
    abort_incomplete_multipart_upload { days_after_initiation = 2 }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "copy" {
  provider   = aws.copy
  bucket     = aws_s3_bucket.copy.id
  depends_on = [aws_s3_bucket_versioning.copy]
  rule {
    id     = "remove-deleted-files"
    status = "Enabled"
    filter {}
    noncurrent_version_expiration { noncurrent_days = 14 }
  }
}

data "aws_iam_policy_document" "tls_only" {
  for_each = { backup = local.backup_arn, copy = local.copy_arn }
  statement {
    sid       = "DenyWithoutTLS"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [each.value, "${each.value}/*"]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "backup" {
  bucket     = aws_s3_bucket.backup.id
  policy     = data.aws_iam_policy_document.tls_only["backup"].json
  depends_on = [aws_s3_bucket_public_access_block.backup]
}

resource "aws_s3_bucket_policy" "copy" {
  provider   = aws.copy
  bucket     = aws_s3_bucket.copy.id
  policy     = data.aws_iam_policy_document.tls_only["copy"].json
  depends_on = [aws_s3_bucket_public_access_block.copy]
}

# ---------- database servers: read and write backups ----------
# Delete is needed to expire old backups. The servers cannot delete old versions,
# so a server that is taken over cannot destroy the backups for good.
data "aws_iam_policy_document" "db_backup" {
  statement {
    sid       = "ListBackups"
    actions   = ["s3:ListBucket"]
    resources = [local.backup_arn]
  }
  statement {
    sid       = "ReadWriteBackups"
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject", "s3:AbortMultipartUpload"]
    resources = ["${local.backup_arn}/*"]
  }
  statement {
    sid       = "EncryptBackups"
    actions   = ["kms:Decrypt", "kms:GenerateDataKey"]
    resources = [aws_kms_key.this["data"].arn]
    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["s3.${var.region}.amazonaws.com"]
    }
  }
}

resource "aws_iam_role_policy" "db_backup" {
  name   = "backup"
  role   = aws_iam_role.host["db"].id
  policy = data.aws_iam_policy_document.db_backup.json
}

# ---------- the S3 service: copy to the second region ----------
data "aws_iam_policy_document" "replication_trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["s3.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [var.account_id]
    }
  }
}

resource "aws_iam_role" "replication" {
  name               = "${local.project}-backup-copy"
  description        = "Used by S3 to copy ${local.project} backups to the second region"
  assume_role_policy = data.aws_iam_policy_document.replication_trust.json
}

data "aws_iam_policy_document" "replication" {
  statement {
    sid       = "ReadSourceSettings"
    actions   = ["s3:GetReplicationConfiguration", "s3:ListBucket"]
    resources = [local.backup_arn]
  }
  statement {
    sid       = "ReadSourceFiles"
    actions   = ["s3:GetObjectVersionForReplication", "s3:GetObjectVersionAcl", "s3:GetObjectVersionTagging"]
    resources = ["${local.backup_arn}/*"]
  }
  statement {
    sid       = "WriteCopies"
    actions   = ["s3:ReplicateObject", "s3:ReplicateDelete", "s3:ReplicateTags"]
    resources = ["${local.copy_arn}/*"]
  }
  statement {
    sid       = "DecryptSource"
    actions   = ["kms:Decrypt"]
    resources = [aws_kms_key.this["data"].arn]
    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["s3.${var.region}.amazonaws.com"]
    }
  }
  statement {
    sid       = "EncryptCopy"
    actions   = ["kms:Encrypt", "kms:GenerateDataKey"]
    resources = [aws_kms_key.copy.arn]
    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["s3.${var.backup_copy_region}.amazonaws.com"]
    }
  }
}

resource "aws_iam_role_policy" "replication" {
  name   = "copy"
  role   = aws_iam_role.replication.id
  policy = data.aws_iam_policy_document.replication.json
}

resource "aws_s3_bucket_replication_configuration" "backup" {
  bucket     = aws_s3_bucket.backup.id
  role       = aws_iam_role.replication.arn
  depends_on = [aws_s3_bucket_versioning.backup, aws_s3_bucket_versioning.copy, aws_iam_role_policy.replication]
  rule {
    id     = "second-region"
    status = "Enabled"
    filter {}
    delete_marker_replication { status = "Enabled" }
    source_selection_criteria {
      sse_kms_encrypted_objects { status = "Enabled" }
    }
    destination {
      bucket        = aws_s3_bucket.copy.arn
      storage_class = "STANDARD"
      encryption_configuration { replica_kms_key_id = aws_kms_key.copy.arn }
    }
  }
}

output "backup_bucket" { value = aws_s3_bucket.backup.id }
output "backup_copy_bucket" { value = aws_s3_bucket.copy.id }
