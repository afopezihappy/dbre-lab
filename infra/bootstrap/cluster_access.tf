# Stage 2 access: what the deploy role needs to build servers, and what the servers may do.
# The same rule as in main.tf applies: new resources must be sent with the lab tag, and
# existing resources must already have it.

locals {
  elb_arn = "arn:aws:elasticloadbalancing:${var.region}:${var.account_id}"
  # Which secrets each kind of server may read. Only the database servers read any here.
  # The RDS rights of ops1 are in rds_access.tf.
  host_secrets = {
    db   = ["postgres-superuser", "postgres-replicator", "patroni-restapi"]
    etcd = []
    ops  = []
    mon  = []
  }
}

# ---------- roles used by the servers ----------
data "aws_iam_policy_document" "host_trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "host" {
  for_each           = local.host_secrets
  name               = "${local.project}-host-${each.key}"
  description        = "Used by ${each.key} servers of ${local.project}"
  assume_role_policy = data.aws_iam_policy_document.host_trust.json
}

resource "aws_iam_instance_profile" "host" {
  for_each = aws_iam_role.host
  name     = each.value.name
  role     = each.value.name
}

# The AWS managed SSM policy also allows reading every parameter in the account.
# These five actions are enough for Session Manager.
data "aws_iam_policy_document" "host" {
  for_each = local.host_secrets
  statement {
    sid = "SessionManager"
    actions = [
      "ssm:UpdateInstanceInformation", "ssmmessages:CreateControlChannel",
      "ssmmessages:CreateDataChannel", "ssmmessages:OpenControlChannel", "ssmmessages:OpenDataChannel",
    ]
    resources = ["*"]
  }
  dynamic "statement" {
    for_each = length(each.value) > 0 ? [each.value] : []
    content {
      sid     = "ReadOwnSecrets"
      actions = ["secretsmanager:GetSecretValue"]
      # Secrets Manager adds six random characters to each name.
      resources = [for name in statement.value : "arn:aws:secretsmanager:${var.region}:${var.account_id}:secret:${local.project}/${name}-??????"]
    }
  }
  dynamic "statement" {
    for_each = length(each.value) > 0 ? [1] : []
    content {
      sid       = "DecryptOwnSecrets"
      actions   = ["kms:Decrypt"]
      resources = [aws_kms_key.this["data"].arn]
      condition {
        test     = "StringEquals"
        variable = "kms:ViaService"
        values   = ["secretsmanager.${var.region}.amazonaws.com"]
      }
    }
  }
}

resource "aws_iam_role_policy" "host" {
  for_each = aws_iam_role.host
  name     = "host"
  role     = each.value.id
  policy   = data.aws_iam_policy_document.host[each.key].json
}

# The lab network, found by tag. Before the foundations stack exists these are empty, and "none"
# keeps the rules closed. After building foundations from scratch, apply this stack again.
data "aws_vpcs" "lab" {
  tags = { Project = local.project }
}

data "aws_subnets" "lab" {
  filter {
    name   = "tag:Project"
    values = [local.project]
  }
  filter { # private subnets only, not the one that holds the NAT gateway
    name   = "tag:Name"
    values = ["${local.project}-private-*"]
  }
}

locals {
  lab_vpc_arns = [for id in coalescelist(data.aws_vpcs.lab.ids, ["none"]) : "${local.ec2_arn}:vpc/${id}"]
  lab_subnets  = coalescelist(data.aws_subnets.lab.ids, ["none"])
}

# ---------- what the deploy role may build ----------
data "aws_iam_policy_document" "deploy_cluster" {
  statement {
    sid       = "CreateServersAndDisks"
    actions   = ["ec2:RunInstances", "ec2:CreateVolume", "ec2:ImportKeyPair"]
    resources = [for type in ["instance", "volume", "key-pair"] : "${local.ec2_arn}:${type}/*"]
    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = [local.project]
    }
  }
  # Terraform cannot tag the network card of a new server, so this rule checks the network instead.
  statement {
    sid       = "NetworkCardsOnlyInLabNetwork"
    actions   = ["ec2:RunInstances"]
    resources = ["${local.ec2_arn}:network-interface/*"]
    condition {
      test     = "ArnEquals"
      variable = "ec2:Vpc"
      values   = local.lab_vpc_arns
    }
  }
  statement {
    sid       = "BootOnlyFromCentOS"
    actions   = ["ec2:RunInstances"]
    resources = ["arn:aws:ec2:${var.region}::image/*"]
    condition {
      test     = "StringEquals"
      variable = "ec2:Owner"
      values   = ["125523088429"] # the CentOS project
    }
  }
  statement {
    sid       = "GiveServersOnlyTheirRoles"
    actions   = ["iam:PassRole"]
    resources = [for r in aws_iam_role.host : r.arn]
    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["ec2.amazonaws.com"]
    }
  }
  statement {
    sid       = "ReadServerProfiles"
    actions   = ["iam:GetInstanceProfile"]
    resources = [for p in aws_iam_instance_profile.host : p.arn]
  }
  statement {
    sid       = "ReadLoadBalancers"
    actions   = ["elasticloadbalancing:Describe*"]
    resources = ["*"]
  }
  statement {
    sid       = "CreateInternalLoadBalancer"
    actions   = ["elasticloadbalancing:CreateLoadBalancer"]
    resources = ["${local.elb_arn}:*"]
    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = [local.project]
    }
    condition {
      test     = "StringEquals"
      variable = "elasticloadbalancing:Scheme"
      values   = ["internal"]
    }
  }
  statement {
    sid       = "LoadBalancerOnlyInLabSubnets"
    effect    = "Deny"
    actions   = ["elasticloadbalancing:CreateLoadBalancer", "elasticloadbalancing:SetSubnets"]
    resources = ["*"]
    condition {
      test     = "ForAnyValue:StringNotEquals"
      variable = "elasticloadbalancing:Subnet"
      values   = local.lab_subnets
    }
  }
  # The rule above does not apply when a request names no subnet, so that case is refused here.
  statement {
    sid       = "LoadBalancerMustNameSubnets"
    effect    = "Deny"
    actions   = ["elasticloadbalancing:CreateLoadBalancer", "elasticloadbalancing:SetSubnets"]
    resources = ["*"]
    condition {
      test     = "Null"
      variable = "elasticloadbalancing:Subnet"
      values   = ["true"]
    }
  }
  statement {
    sid       = "CreateTargetGroup"
    actions   = ["elasticloadbalancing:CreateTargetGroup"]
    resources = ["${local.elb_arn}:*"]
    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = [local.project]
    }
  }
  # Tags can be added only while creating something. Otherwise this role could tag a load
  # balancer of another system as its own and then change it.
  statement {
    sid       = "TagLoadBalancerOnlyWhileCreating"
    actions   = ["elasticloadbalancing:AddTags"]
    resources = ["${local.elb_arn}:*"]
    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = [local.project]
    }
    condition {
      test     = "StringEquals"
      variable = "elasticloadbalancing:CreateAction"
      values   = ["CreateLoadBalancer", "CreateTargetGroup", "CreateListener"]
    }
  }
  statement {
    sid       = "ChangeOwnedLoadBalancer"
    actions   = ["elasticloadbalancing:*"]
    resources = ["${local.elb_arn}:*"]
    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Project"
      values   = [local.project]
    }
  }
  statement {
    sid       = "EncryptDisks"
    actions   = ["kms:Decrypt", "kms:GenerateDataKeyWithoutPlaintext", "kms:ReEncrypt*"]
    resources = [aws_kms_key.this["data"].arn]
    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["ec2.${var.region}.amazonaws.com"]
    }
  }
  statement {
    sid       = "LetDisksUseTheKey"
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
      values   = ["ec2.${var.region}.amazonaws.com"]
    }
  }
  statement {
    sid       = "ReadWriteClusterState"
    actions   = ["s3:GetObject", "s3:PutObject"]
    resources = ["${aws_s3_bucket.state.arn}/cluster/*"]
  }
  statement {
    sid       = "ReleaseClusterStateLock"
    actions   = ["s3:DeleteObject"]
    resources = ["${aws_s3_bucket.state.arn}/cluster/*.tflock"]
  }
}

resource "aws_iam_role_policy" "deploy_cluster" {
  name   = "cluster"
  role   = aws_iam_role.deploy.id
  policy = data.aws_iam_policy_document.deploy_cluster.json
}
