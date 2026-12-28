# Stage 5 access: RDS for the deploy role, the role of RDS Proxy, and what ops1 may log in as.
# Application logins use IAM tokens that live 15 minutes, so no password is stored for them.
locals {
  rds_arn     = "arn:aws:rds:${var.region}:${var.account_id}"
  rds_name    = "${local.project}-app"
  rds_secrets = "arn:aws:secretsmanager:${var.region}:${var.account_id}:secret:rds!db-*"
  # The part after the slash is the database user. These names exist only in this lab.
  rds_login = "arn:aws:rds-db:${var.region}:${var.account_id}:dbuser:*"
}

data "aws_iam_policy_document" "deploy_rds" {
  statement {
    sid       = "ReadDatabases"
    actions   = ["rds:Describe*", "rds:ListTagsForResource", "cloudwatch:DescribeAlarms", "cloudwatch:ListTagsForResource"]
    resources = ["*"]
  }
  statement {
    sid = "CreateDatabase"
    actions = [
      "rds:CreateDBInstance", "rds:CreateDBParameterGroup", "rds:CreateDBSubnetGroup",
      "rds:CreateDBProxy", "rds:AddTagsToResource",
    ]
    resources = ["*"]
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
  # Without this the role could tag a database of another system as its own and then change it.
  statement {
    sid           = "NeverTagOthers"
    effect        = "Deny"
    actions       = ["rds:AddTagsToResource"]
    not_resources = ["${local.rds_arn}:*:${local.project}*", "${local.rds_arn}:db-proxy:*", "${local.rds_arn}:target-group:*"]
  }
  statement {
    sid       = "NeverPublic"
    effect    = "Deny"
    actions   = ["rds:CreateDBInstance", "rds:ModifyDBInstance"]
    resources = ["*"]
    condition {
      test     = "Bool"
      variable = "rds:PubliclyAccessible"
      values   = ["true"]
    }
  }
  statement {
    sid       = "ChangeOwnedDatabase"
    actions   = ["rds:*"]
    resources = ["${local.rds_arn}:*"]
    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Project"
      values   = [local.project]
    }
  }
  # AWS creates the proxy's target group itself, without our tag.
  statement {
    sid       = "ProxyTargets"
    actions   = ["rds:ModifyDBProxyTargetGroup", "rds:RegisterDBProxyTargets", "rds:DeregisterDBProxyTargets"]
    resources = ["${local.rds_arn}:target-group:*"]
  }
  statement {
    sid       = "GiveProxyOnlyItsRole"
    actions   = ["iam:PassRole"]
    resources = [aws_iam_role.rds_proxy.arn]
    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["rds.amazonaws.com"]
    }
  }
  statement {
    sid       = "RdsServiceRole" # AWS makes this role once per account, on the first database or proxy
    actions   = ["iam:CreateServiceLinkedRole"]
    resources = ["${local.account}:role/aws-service-role/rds.amazonaws.com/*"]
    condition {
      test     = "StringEquals"
      variable = "iam:AWSServiceName"
      values   = ["rds.amazonaws.com"]
    }
  }
  # RDS writes the master password into a secret of its own. This role can create it, not read it.
  statement {
    sid       = "LetRdsStoreItsPassword"
    actions   = ["secretsmanager:CreateSecret", "secretsmanager:TagResource"]
    resources = [local.rds_secrets]
  }
  # RDS looks at AWS's default Secrets Manager key even when we name our own. CreateDBInstance fails
  # without this, and the error names the wrong key. Metadata only.
  statement {
    sid       = "ReadDefaultSecretsKeyMetadata"
    actions   = ["kms:DescribeKey"]
    resources = ["arn:aws:kms:${var.region}:${var.account_id}:key/*"]
    condition {
      test     = "ForAnyValue:StringEquals"
      variable = "kms:ResourceAliases"
      values   = ["alias/aws/secretsmanager"]
    }
  }
  statement {
    sid       = "EncryptDatabase"
    actions   = ["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKey*", "kms:ReEncrypt*"]
    resources = [aws_kms_key.this["data"].arn]
    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["rds.${var.region}.amazonaws.com"]
    }
  }
  statement {
    sid       = "LetRdsUseTheKey"
    actions   = ["kms:CreateGrant"]
    resources = [aws_kms_key.this["data"].arn]
    condition {
      test     = "Bool"
      variable = "kms:GrantIsForAWSResource"
      values   = ["true"]
    }
    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["rds.${var.region}.amazonaws.com", "secretsmanager.${var.region}.amazonaws.com"]
    }
  }
  statement {
    sid       = "Alarms"
    actions   = ["cloudwatch:PutMetricAlarm", "cloudwatch:DeleteAlarms", "cloudwatch:TagResource", "cloudwatch:UntagResource"]
    resources = ["arn:aws:cloudwatch:${var.region}:${var.account_id}:alarm:${local.project}-*"]
  }
}

# A separate policy, because the rules inside one role may hold 10,240 characters in total.
resource "aws_iam_policy" "deploy_rds" {
  name        = "${local.project}-deploy-rds"
  description = "RDS part of the ${local.project} deploy role"
  policy      = data.aws_iam_policy_document.deploy_rds.json
}

resource "aws_iam_role_policy_attachment" "deploy_rds" {
  role       = aws_iam_role.deploy.name
  policy_arn = aws_iam_policy.deploy_rds.arn
}

# ---------- RDS Proxy: logs in to the database as the application user only ----------
data "aws_iam_policy_document" "rds_trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["rds.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [var.account_id]
    }
  }
}

resource "aws_iam_role" "rds_proxy" {
  name               = "${local.project}-rds-proxy"
  description        = "Used by RDS Proxy of ${local.project}"
  assume_role_policy = data.aws_iam_policy_document.rds_trust.json
}

data "aws_iam_policy_document" "rds_proxy" {
  statement {
    sid       = "LogInAsTheApplication"
    actions   = ["rds-db:connect"]
    resources = ["${local.rds_login}/lab_app"]
  }
}

resource "aws_iam_role_policy" "rds_proxy" {
  name   = "login"
  role   = aws_iam_role.rds_proxy.id
  policy = data.aws_iam_policy_document.rds_proxy.json
}

# ---------- ops1: migrations and drills on RDS ----------
data "aws_iam_policy_document" "ops_rds" {
  statement {
    sid       = "LogInWithTokens"
    actions   = ["rds-db:connect"]
    resources = ["${local.rds_login}/lab_app", "${local.rds_login}/lab_migrator", "${local.rds_login}/lab_monitor"]
  }
  # Needed to create the roles above. Only the password of the lab's own database.
  statement {
    sid       = "ReadMasterPassword"
    actions   = ["secretsmanager:GetSecretValue"]
    resources = [local.rds_secrets]
    condition {
      test     = "ArnEquals"
      variable = "aws:ResourceTag/aws:rds:primaryDBInstanceArn"
      values   = ["${local.rds_arn}:db:${local.rds_name}"]
    }
  }
  statement {
    sid       = "DecryptMasterPassword"
    actions   = ["kms:Decrypt"]
    resources = [aws_kms_key.this["data"].arn]
    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["secretsmanager.${var.region}.amazonaws.com"]
    }
  }
}

resource "aws_iam_role_policy" "ops_rds" {
  name   = "rds"
  role   = aws_iam_role.host["ops"].id
  policy = data.aws_iam_policy_document.ops_rds.json
}

output "rds_proxy_role_arn" { value = aws_iam_role.rds_proxy.arn }
