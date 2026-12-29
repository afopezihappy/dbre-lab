# Who may do what. The server can start and delete workers. The workers do the work on the labs that are
# named in var.labs, and on no other system in the account. Neither can create or change a role.
locals {
  labs        = toset(var.labs)
  lab_aliases = { for k in ["state", "data"] : k => [for lab in local.labs : "alias/${lab}-${k}"] }
}

data "aws_iam_policy_document" "ec2_trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "this" {
  for_each           = { server = "Jenkins server: starts and deletes workers", worker = "Jenkins workers: build and check the labs" }
  name               = "${local.name}-${each.key}"
  description        = each.value
  assume_role_policy = data.aws_iam_policy_document.ec2_trust.json
}

resource "aws_iam_instance_profile" "this" {
  for_each = aws_iam_role.this
  name     = each.value.name
  role     = each.value.name
}

# ---------- server ----------
data "aws_iam_policy_document" "server" {
  statement {
    sid = "SessionManager" # the only way in, for the web page and for repairs
    actions = [
      "ssm:UpdateInstanceInformation", "ssmmessages:CreateControlChannel", "ssmmessages:CreateDataChannel",
      "ssmmessages:OpenControlChannel", "ssmmessages:OpenDataChannel",
      "ec2messages:AcknowledgeMessage", "ec2messages:DeleteMessage", "ec2messages:FailMessage",
      "ec2messages:GetEndpoint", "ec2messages:GetMessages", "ec2messages:SendReply",
    ]
    resources = ["*"]
  }
  statement {
    sid       = "ReadOwnSecrets"
    actions   = ["secretsmanager:GetSecretValue"]
    resources = [for s in aws_secretsmanager_secret.this : s.arn]
  }
  statement {
    sid       = "DecryptOwnSecrets"
    actions   = ["kms:Decrypt"]
    resources = [aws_kms_key.this.arn]
    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["secretsmanager.${var.region}.amazonaws.com"]
    }
  }
  statement {
    sid = "LookAtServers" # AWS offers no narrower rule for these calls
    actions = [
      "ec2:DescribeInstances", "ec2:DescribeInstanceTypes", "ec2:DescribeKeyPairs", "ec2:DescribeRegions", "ec2:DescribeImages",
      "ec2:DescribeAvailabilityZones", "ec2:DescribeSecurityGroups", "ec2:DescribeSubnets", "ec2:DescribeSpotInstanceRequests",
    ]
    resources = ["*"]
  }
  statement {
    sid       = "StartOnlyWorkers"
    actions   = ["ec2:RunInstances"]
    resources = ["${local.ec2}:instance/*"]
    condition {
      test     = "StringEquals"
      variable = "ec2:InstanceType"
      values   = [var.instance_type]
    }
    condition {
      test     = "ArnEquals"
      variable = "ec2:InstanceProfile"
      values   = [aws_iam_instance_profile.this["worker"].arn]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = [local.name]
    }
  }
  statement {
    sid     = "StartWorkersOnlyHere"
    actions = ["ec2:RunInstances"]
    resources = [
      aws_subnet.this["private"].arn, aws_security_group.this["worker"].arn, aws_key_pair.worker.arn,
      "${local.ec2}:volume/*", "${local.ec2}:network-interface/*",
    ]
  }
  statement {
    sid       = "BootOnlyFromAmazonLinux"
    actions   = ["ec2:RunInstances"]
    resources = ["arn:aws:ec2:${var.region}::image/*"]
    condition {
      test     = "StringEquals"
      variable = "ec2:Owner"
      values   = ["amazon"]
    }
  }
  statement {
    sid       = "TagOnlyWhileCreating"
    actions   = ["ec2:CreateTags"]
    resources = ["${local.ec2}:instance/*", "${local.ec2}:volume/*", "${local.ec2}:network-interface/*"]
    condition {
      test     = "StringEquals"
      variable = "ec2:CreateAction"
      values   = ["RunInstances"]
    }
  }
  statement {
    sid       = "DeleteOnlyWorkers"
    actions   = ["ec2:TerminateInstances", "ec2:StopInstances", "ec2:StartInstances", "ec2:GetConsoleOutput"]
    resources = ["${local.ec2}:instance/*"]
    condition {
      test     = "ArnEquals"
      variable = "ec2:InstanceProfile"
      values   = [aws_iam_instance_profile.this["worker"].arn]
    }
  }
  statement {
    sid       = "GiveWorkersOnlyTheirRole"
    actions   = ["iam:PassRole"]
    resources = [aws_iam_role.this["worker"].arn]
    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role_policy" "server" {
  name   = "server"
  role   = aws_iam_role.this["server"].id
  policy = data.aws_iam_policy_document.server.json
}

# ---------- workers ----------
data "aws_iam_policy_document" "worker" {
  # Terraform works through the deploy role of each lab, which can change only what carries the tag of that lab.
  statement {
    sid       = "BuildTheLabs"
    actions   = ["sts:AssumeRole"]
    resources = [for lab in local.labs : "${local.iam}:role/${lab}-deploy"]
  }
  statement {
    sid       = "ReachLabServers"
    actions   = ["ssm:StartSession"]
    resources = ["${local.ec2}:instance/*"]
    condition {
      test     = "StringEquals"
      variable = "ssm:resourceTag/Project"
      values   = local.labs
    }
  }
  statement {
    sid       = "OnlySSH"
    actions   = ["ssm:StartSession"]
    resources = ["arn:aws:ssm:${var.region}::document/AWS-StartSSHSession"]
  }
  statement {
    sid       = "EndOwnSessions" # a session is named after the worker that opened it
    actions   = ["ssm:TerminateSession", "ssm:ResumeSession"]
    resources = ["arn:aws:ssm:${var.region}:${var.account_id}:session/i-*"]
  }
  statement {
    sid       = "LookBeforeBuilding"
    actions   = ["ec2:DescribeImages", "ec2:DescribeAddresses", "servicequotas:GetServiceQuota", "secretsmanager:ListSecrets"]
    resources = ["*"]
  }
  statement {
    sid       = "GiveLabSecretsAValue" # it can write them, not read them
    actions   = ["secretsmanager:DescribeSecret", "secretsmanager:PutSecretValue"]
    resources = [for lab in local.labs : "arn:aws:secretsmanager:${var.region}:${var.account_id}:secret:${lab}/*"]
  }
  statement {
    sid     = "ReadBackupsAndState"
    actions = ["s3:ListBucket", "s3:GetObject"]
    resources = flatten([for lab in local.labs : [
      "arn:aws:s3:::${lab}-backup-*", "arn:aws:s3:::${lab}-tfstate-*",
    ]])
  }
  statement {
    sid       = "UseTheKeysOfTheLabs"
    actions   = ["kms:Decrypt", "kms:GenerateDataKey"]
    resources = ["arn:aws:kms:${var.region}:${var.account_id}:key/*"]
    condition {
      test     = "ForAnyValue:StringEquals"
      variable = "kms:ResourceAliases"
      values   = concat(local.lab_aliases.state, local.lab_aliases.data)
    }
    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["s3.${var.region}.amazonaws.com", "secretsmanager.${var.region}.amazonaws.com"]
    }
  }
  statement {
    sid       = "LabFiles"
    actions   = ["s3:GetObject", "s3:PutObject"]
    resources = [for folder in ["labs", "logs", "restore-tests"] : "${aws_s3_bucket.files.arn}/${folder}/*"]
  }
  statement {
    sid       = "ListLabFiles"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.files.arn]
  }
  statement {
    sid       = "EncryptLabFiles"
    actions   = ["kms:Decrypt", "kms:GenerateDataKey"]
    resources = [aws_kms_key.this.arn]
    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["s3.${var.region}.amazonaws.com"]
    }
  }
  statement {
    sid       = "TellSomebody" # a job that fails sends a mail through the alert topic of the lab
    actions   = ["sns:Publish"]
    resources = [for lab in local.labs : "arn:aws:sns:${var.region}:${var.account_id}:${lab}-alerts"]
  }
}

# The check "terraform-bootstrap" compares the access rules of a lab with the code. It reads them, no more.
data "aws_iam_policy_document" "worker_read" {
  statement {
    sid     = "ReadAccessRules"
    actions = ["iam:Get*", "iam:List*"]
    resources = flatten([for lab in local.labs : [
      "${local.iam}:role/${lab}-*", "${local.iam}:policy/${lab}-*", "${local.iam}:instance-profile/${lab}-*",
    ]])
  }
  statement {
    sid = "ReadKeySettings"
    actions = [
      "kms:DescribeKey", "kms:GetKeyPolicy", "kms:GetKeyRotationStatus", "kms:ListResourceTags", "kms:ListAliases",
      "ec2:DescribeVpcs", "ec2:DescribeSubnets",
    ]
    resources = ["*"]
  }
  statement {
    sid = "ReadBucketSettings"
    actions = [
      "s3:GetBucket*", "s3:GetEncryptionConfiguration", "s3:GetLifecycleConfiguration",
      "s3:GetReplicationConfiguration", "s3:GetAccelerateConfiguration", "s3:ListTagsForResource",
    ]
    resources = [for lab in local.labs : "arn:aws:s3:::${lab}-*"]
  }
  statement {
    sid       = "ReadBudget"
    actions   = ["budgets:ViewBudget", "budgets:ListTagsForResource"]
    resources = [for lab in local.labs : "arn:aws:budgets::${var.account_id}:budget/${lab}-monthly"]
  }
}

resource "aws_iam_role_policy" "worker" {
  for_each = { work = data.aws_iam_policy_document.worker.json, read = data.aws_iam_policy_document.worker_read.json }
  name     = each.key
  role     = aws_iam_role.this["worker"].id
  policy   = each.value
}
