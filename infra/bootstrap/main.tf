# Bootstrap: what must exist before anything else. Applied once with the admin profile.
# State starts local, then moves into the bucket created here (see infra/README.md).
terraform {
  required_version = ">= 1.17.0, < 2.0.0"
  required_providers {
    aws    = { source = "hashicorp/aws", version = "6.75.0" }
    random = { source = "hashicorp/random", version = "3.9.1" }
  }
}

provider "aws" {
  region              = var.region
  profile             = var.aws_profile
  allowed_account_ids = [var.account_id] # stops if the profile points somewhere else
  default_tags { tags = local.tags }
}

locals {
  project    = var.project
  tags       = { Project = local.project, ManagedBy = "terraform", Stack = "bootstrap" }
  account    = "arn:aws:iam::${var.account_id}"
  ec2_arn    = "arn:aws:ec2:${var.region}:${var.account_id}"
  secret_arn = "arn:aws:secretsmanager:${var.region}:${var.account_id}:secret:${local.project}/*"
}

# ---------- encryption keys ----------
# Two keys: one for Terraform state, one for lab data (volumes, secrets, RDS, backups).
resource "aws_kms_key" "this" {
  for_each                = { state = "Terraform state", data = "volumes, secrets, RDS and backups" }
  description             = "${local.project} ${each.value}"
  enable_key_rotation     = true
  deletion_window_in_days = 7
  lifecycle { prevent_destroy = true }
}

resource "aws_kms_alias" "this" {
  for_each      = aws_kms_key.this
  name          = "alias/${local.project}-${each.key}"
  target_key_id = each.value.key_id
}

# ---------- state bucket ----------
resource "random_id" "bucket" { byte_length = 4 }

resource "aws_s3_bucket" "state" {
  bucket = "${local.project}-tfstate-${random_id.bucket.hex}"
  lifecycle { prevent_destroy = true }
}

resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id
  versioning_configuration { status = "Enabled" }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.state.id
  rule {
    bucket_key_enabled = true
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.this["state"].arn
    }
  }
}

resource "aws_s3_bucket_public_access_block" "state" {
  bucket                  = aws_s3_bucket.state.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "state" {
  bucket     = aws_s3_bucket.state.id
  depends_on = [aws_s3_bucket_versioning.state]
  rule {
    id     = "expire-old-state-versions"
    status = "Enabled"
    filter {}
    noncurrent_version_expiration { noncurrent_days = 90 }
    abort_incomplete_multipart_upload { days_after_initiation = 7 }
  }
}

data "aws_iam_policy_document" "state_bucket" {
  statement {
    sid       = "DenyWithoutTLS"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [aws_s3_bucket.state.arn, "${aws_s3_bucket.state.arn}/*"]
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

resource "aws_s3_bucket_policy" "state" {
  bucket     = aws_s3_bucket.state.id
  policy     = data.aws_iam_policy_document.state_bucket.json
  depends_on = [aws_s3_bucket_public_access_block.state]
}

# ---------- roles ----------
data "aws_iam_policy_document" "trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "AWS"
      identifiers = concat(["${local.account}:user/${var.admin_user}"], var.automation_role_arns)
    }
  }
}

data "aws_iam_policy_document" "trust_reader" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "AWS"
      identifiers = ["${local.account}:user/${var.admin_user}"]
    }
  }
}

resource "aws_iam_role" "deploy" {
  name                 = "${local.project}-deploy"
  description          = "Terraform for ${local.project}. Changes only resources tagged Project=${local.project}."
  assume_role_policy   = data.aws_iam_policy_document.trust.json
  max_session_duration = 3600
}

# How the EC2 rules work: AWS checks every resource a request touches.
#   Create     - the NEW resource must be sent with our tag.
#   OwnedOnly  - every EXISTING resource must already have our tag.
# So a subnet can be created only inside our own VPC, and nothing untagged can be changed.
data "aws_iam_policy_document" "deploy" {
  statement {
    sid       = "ReadMetadata"
    actions   = ["ec2:Describe*", "ec2:GetManagedPrefixListEntries", "kms:ListAliases", "sts:GetCallerIdentity"]
    resources = ["*"]
  }
  # Instance user data and launch templates of other systems can hold secrets.
  statement {
    sid       = "NoInstanceContents"
    effect    = "Deny"
    actions   = ["ec2:DescribeInstanceAttribute", "ec2:DescribeLaunchTemplateVersions"]
    resources = ["*"]
    condition { # also true when the tag is missing, so only lab servers are exempt
      test     = "StringNotEquals"
      variable = "aws:ResourceTag/Project"
      values   = [local.project]
    }
  }
  statement {
    sid = "Create"
    actions = [
      "ec2:CreateVpc", "ec2:CreateSubnet", "ec2:CreateRouteTable", "ec2:CreateInternetGateway",
      "ec2:CreateNatGateway", "ec2:AllocateAddress", "ec2:CreateSecurityGroup",
      "ec2:AuthorizeSecurityGroupIngress", "ec2:AuthorizeSecurityGroupEgress", "ec2:CreateVpcEndpoint",
    ]
    resources = [for type in [
      "vpc", "subnet", "route-table", "internet-gateway", "natgateway", "elastic-ip",
      "security-group", "security-group-rule", "vpc-endpoint",
    ] : "${local.ec2_arn}:${type}/*"]
    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = [local.project]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = [var.region]
    }
  }
  statement {
    sid       = "TagOnlyWhileCreating"
    actions   = ["ec2:CreateTags"]
    resources = ["${local.ec2_arn}:*/*"]
    condition {
      test     = "Null"
      variable = "ec2:CreateAction"
      values   = ["false"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = [local.project]
    }
  }
  statement {
    sid       = "OwnedOnly"
    actions   = ["ec2:*"]
    resources = ["${local.ec2_arn}:*/*"]
    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Project"
      values   = [local.project]
    }
  }
  statement {
    sid = "Secrets"
    actions = [
      "secretsmanager:CreateSecret", "secretsmanager:DeleteSecret", "secretsmanager:DescribeSecret",
      "secretsmanager:GetResourcePolicy", "secretsmanager:TagResource", "secretsmanager:UntagResource",
      "secretsmanager:UpdateSecret",
    ]
    resources = [local.secret_arn]
  }
  statement {
    sid       = "ReadKeyMetadata"
    actions   = ["kms:DescribeKey"]
    resources = [for k in aws_kms_key.this : k.arn]
  }
  statement {
    sid       = "UseStateKey"
    actions   = ["kms:Decrypt", "kms:GenerateDataKey"]
    resources = [aws_kms_key.this["state"].arn]
  }
  # Secrets Manager tests the key when a secret is created, even an empty one.
  # The condition stops the role from decrypting anything with this key directly.
  statement {
    sid       = "UseDataKeyThroughSecretsManager"
    actions   = ["kms:Decrypt", "kms:GenerateDataKey"]
    resources = [aws_kms_key.this["data"].arn]
    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["secretsmanager.${var.region}.amazonaws.com"]
    }
  }
  statement {
    sid       = "ListState"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.state.arn]
  }
  statement {
    sid       = "ReadWriteState"
    actions   = ["s3:GetObject", "s3:PutObject"]
    resources = ["${aws_s3_bucket.state.arn}/foundations/*"]
  }
  statement {
    sid       = "ReleaseStateLock"
    actions   = ["s3:DeleteObject"]
    resources = ["${aws_s3_bucket.state.arn}/foundations/*.tflock"]
  }
}

resource "aws_iam_role_policy" "deploy" {
  name   = "foundations"
  role   = aws_iam_role.deploy.id
  policy = data.aws_iam_policy_document.deploy.json
}

resource "aws_iam_role" "readonly" {
  name                 = "${local.project}-readonly"
  description          = "Reviewers of ${local.project}. Metadata only, no secrets and no data."
  assume_role_policy   = data.aws_iam_policy_document.trust_reader.json
  max_session_duration = 3600
}

# Describe calls cannot be limited by tag, so this role sees the names of other
# resources in the account. It can change nothing and read no contents.
data "aws_iam_policy_document" "readonly" {
  statement {
    sid = "Metadata"
    actions = [
      "ec2:Describe*", "rds:Describe*", "elasticloadbalancing:Describe*", "cloudwatch:Describe*",
      "kms:DescribeKey", "kms:GetKeyRotationStatus", "kms:ListAliases", "tag:GetResources",
      "servicequotas:Get*", "servicequotas:List*",
    ]
    resources = ["*"]
  }
  statement {
    sid       = "NoContents"
    effect    = "Deny"
    actions   = ["secretsmanager:GetSecretValue", "kms:Decrypt", "s3:GetObject", "ec2:DescribeInstanceAttribute", "ec2:DescribeLaunchTemplateVersions"]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "readonly" {
  name   = "metadata"
  role   = aws_iam_role.readonly.id
  policy = data.aws_iam_policy_document.readonly.json
}

# ---------- budget ----------
# Counts only spending tagged Project=dbre-lab. The tag must be activated once in the
# billing console by the owner, otherwise this budget reads zero.
resource "aws_budgets_budget" "lab" {
  name         = "${local.project}-monthly"
  budget_type  = "COST"
  limit_amount = tostring(var.monthly_cap_usd)
  limit_unit   = "USD"
  time_unit    = "MONTHLY"
  cost_filter {
    name   = "TagKeyValue"
    values = [join("$", ["user:Project", local.project])] # a double dollar would be an escape
  }
  dynamic "notification" {
    for_each = [50, 80, 100]
    content {
      comparison_operator        = "GREATER_THAN"
      notification_type          = "ACTUAL"
      threshold                  = notification.value
      threshold_type             = "PERCENTAGE"
      subscriber_email_addresses = [var.alert_email]
    }
  }
}
