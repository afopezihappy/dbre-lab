# Jenkins in AWS: its own private network, one server that only plans and shows work, and the role of the
# workers. A worker is a second server that Jenkins starts for one job and deletes afterwards.
# Applied with the admin profile, because it creates access rules. Jenkins itself cannot change them.
terraform {
  required_version = ">= 1.17.0, < 2.0.0"
  required_providers {
    aws    = { source = "hashicorp/aws", version = "6.75.0" }
    random = { source = "hashicorp/random", version = "3.9.1" }
  }
  backend "s3" {
    key          = "jenkins/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region              = var.region
  profile             = var.aws_profile
  allowed_account_ids = [var.account_id]
  default_tags { tags = local.tags }
}

locals {
  name = "dbre-jenkins"
  tags = { Project = local.name, ManagedBy = "terraform", Stack = "jenkins" }
  ec2  = "arn:aws:ec2:${var.region}:${var.account_id}"
  iam  = "arn:aws:iam::${var.account_id}"
}

# ---------- network: a private part for the servers, a public part that holds only the NAT gateway ----------
resource "aws_vpc" "this" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = { Name = local.name }
}

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = local.name }
}

resource "aws_subnet" "this" {
  for_each             = { private = 1, public = 0 }
  vpc_id               = aws_vpc.this.id
  availability_zone_id = "use1-az1"
  cidr_block           = cidrsubnet(var.vpc_cidr, 2, each.value)
  tags                 = { Name = "${local.name}-${each.key}" }
}

resource "aws_eip" "nat" {
  domain = "vpc"
  tags   = { Name = "${local.name}-nat" }
}

resource "aws_nat_gateway" "this" {
  allocation_id = aws_eip.nat.id
  subnet_id     = aws_subnet.this["public"].id
  depends_on    = [aws_internet_gateway.this]
  tags          = { Name = local.name }
}

resource "aws_route_table" "this" {
  for_each = aws_subnet.this
  vpc_id   = aws_vpc.this.id
  tags     = { Name = "${local.name}-${each.key}" }
}

resource "aws_route" "public" {
  route_table_id         = aws_route_table.this["public"].id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.this.id
}

resource "aws_route" "private" {
  route_table_id         = aws_route_table.this["private"].id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.this.id
}

resource "aws_route_table_association" "this" {
  for_each       = aws_subnet.this
  subnet_id      = each.value.id
  route_table_id = aws_route_table.this[each.key].id
}

resource "aws_vpc_endpoint" "s3" { # free, and keeps backups off the NAT gateway, which charges per GB
  vpc_id          = aws_vpc.this.id
  service_name    = "com.amazonaws.${var.region}.s3"
  route_table_ids = [aws_route_table.this["private"].id]
  tags            = { Name = "${local.name}-s3" }
}

# ---------- firewall: nothing comes in from outside. Jenkins reaches its workers over SSH ----------
resource "aws_security_group" "this" {
  for_each    = { server = "Jenkins server", worker = "Jenkins workers" }
  name        = "${local.name}-${each.key}"
  description = each.value
  vpc_id      = aws_vpc.this.id
  tags        = { Name = "${local.name}-${each.key}" }
}

resource "aws_vpc_security_group_egress_rule" "https" {
  for_each          = aws_security_group.this
  security_group_id = each.value.id
  description       = "HTTPS to GitHub, AWS and package sources"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_egress_rule" "ssh" {
  security_group_id            = aws_security_group.this["server"].id
  description                  = "SSH to the workers"
  ip_protocol                  = "tcp"
  from_port                    = 22
  to_port                      = 22
  referenced_security_group_id = aws_security_group.this["worker"].id
}

resource "aws_vpc_security_group_ingress_rule" "ssh" {
  security_group_id            = aws_security_group.this["worker"].id
  description                  = "SSH from the Jenkins server"
  ip_protocol                  = "tcp"
  from_port                    = 22
  to_port                      = 22
  referenced_security_group_id = aws_security_group.this["server"].id
}

# ---------- encrypted storage for the settings and keys of the labs ----------
resource "aws_kms_key" "this" {
  description             = "${local.name}: lab files and Jenkins secrets"
  enable_key_rotation     = true
  deletion_window_in_days = 7
}

resource "random_id" "bucket" { byte_length = 4 }

resource "aws_s3_bucket" "files" {
  bucket = "${local.name}-files-${random_id.bucket.hex}"
}

resource "aws_s3_bucket_versioning" "files" { # an earlier state of the files can be brought back
  bucket = aws_s3_bucket.files.id
  versioning_configuration { status = "Enabled" }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "files" {
  bucket = aws_s3_bucket.files.id
  rule {
    bucket_key_enabled = true
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.this.arn
    }
  }
}

resource "aws_s3_bucket_public_access_block" "files" {
  bucket                  = aws_s3_bucket.files.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "files" {
  bucket     = aws_s3_bucket.files.id
  depends_on = [aws_s3_bucket_versioning.files]
  rule {
    id     = "old-versions"
    status = "Enabled"
    filter {}
    noncurrent_version_expiration { noncurrent_days = 90 }
  }
  rule {
    id     = "logs"
    status = "Enabled"
    filter { prefix = "logs/" }
    expiration { days = 90 }
  }
}

data "aws_iam_policy_document" "files" {
  statement {
    sid       = "DenyWithoutTLS"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [aws_s3_bucket.files.arn, "${aws_s3_bucket.files.arn}/*"]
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

resource "aws_s3_bucket_policy" "files" {
  bucket     = aws_s3_bucket.files.id
  policy     = data.aws_iam_policy_document.files.json
  depends_on = [aws_s3_bucket_public_access_block.files]
}

# Containers only. jenkins/create.sh writes the values, so they never enter the Terraform state.
resource "aws_secretsmanager_secret" "this" {
  for_each                = toset(["admin-password", "worker-key"])
  name                    = "${local.name}/${each.value}"
  kms_key_id              = aws_kms_key.this.arn
  recovery_window_in_days = 0 # random values that create.sh can make again
}

# ---------- the server ----------
data "aws_ssm_parameter" "image" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

resource "aws_key_pair" "worker" {
  key_name   = "${local.name}-worker"
  public_key = file(var.worker_public_key_file)
}

resource "aws_instance" "server" {
  ami                         = data.aws_ssm_parameter.image.insecure_value
  instance_type               = var.instance_type
  subnet_id                   = aws_subnet.this["private"].id
  iam_instance_profile        = aws_iam_instance_profile.this["server"].name
  vpc_security_group_ids      = [aws_security_group.this["server"].id]
  associate_public_ip_address = false
  user_data = templatefile("${path.module}/first-boot.sh", {
    repo   = var.repo_url
    branch = var.repo_branch
    settings = join("\n", [
      "AWS_REGION=${var.region}",
      "REPO_URL=${var.repo_url}",
      "REPO_BRANCH=${var.repo_branch}",
      "FILES_BUCKET=${aws_s3_bucket.files.id}",
      "WORKER_IMAGE=${data.aws_ssm_parameter.image.insecure_value}",
      "WORKER_TYPE=${var.instance_type}",
      "WORKER_SUBNET=${aws_subnet.this["private"].id}",
      "WORKER_GROUP=${aws_security_group.this["worker"].name}",
      "WORKER_PROFILE=${aws_iam_instance_profile.this["worker"].arn}",
    ])
  })
  credit_specification { cpu_credits = "standard" }
  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 2 # Jenkins runs in a container, one step further away
  }
  root_block_device {
    volume_size = 30
    volume_type = "gp3"
    encrypted   = true
  }
  tags       = { Name = "${local.name}-server" }
  depends_on = [aws_route.private, aws_route_table_association.this, aws_iam_role_policy.server]
  # A newer image must not replace the server and its job history by surprise.
  lifecycle { ignore_changes = [ami, user_data] }
}
