# Foundations: network, private access to AWS services, and empty secret containers.
# Applied through the dbre-lab-deploy role, never with the admin profile directly.
terraform {
  required_version = ">= 1.17.0, < 2.0.0"
  required_providers {
    aws = { source = "hashicorp/aws", version = "6.75.0" }
  }
  backend "s3" {
    key          = "foundations/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region              = var.region
  profile             = var.aws_profile
  allowed_account_ids = [var.account_id]
  assume_role {
    role_arn     = var.deploy_role_arn
    session_name = "${var.project}-foundations"
  }
  default_tags { tags = local.tags }
}

locals {
  project = var.project
  tags    = { Project = local.project, ManagedBy = "terraform", Stack = "foundations" }
  # Zone IDs are the same physical zone in every account; names are not.
  # use1-az3 is left out because RDS Proxy does not support it.
  zones     = { az1 = "use1-az1", az2 = "use1-az2", az4 = "use1-az4" }
  zone_keys = sort(keys(local.zones))
}

# ---------- network ----------
resource "aws_vpc" "this" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = { Name = local.project }
}

resource "aws_subnet" "private" {
  for_each             = local.zones
  vpc_id               = aws_vpc.this.id
  availability_zone_id = each.value
  cidr_block           = cidrsubnet(var.vpc_cidr, 8, 10 + index(local.zone_keys, each.key))
  tags                 = { Name = "${local.project}-private-${each.key}" }
}

resource "aws_route_table" "private" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = "${local.project}-private" }
}

resource "aws_route_table_association" "private" {
  for_each       = aws_subnet.private
  subnet_id      = each.value.id
  route_table_id = aws_route_table.private.id
}

# ---------- NAT, for package installs only ----------
# Off by default. Needs a free Elastic IP. The public subnet holds nothing but the gateway.
resource "aws_internet_gateway" "this" {
  count  = var.nat_enabled ? 1 : 0
  vpc_id = aws_vpc.this.id
  tags   = { Name = local.project }
}

resource "aws_subnet" "public" {
  count                = var.nat_enabled ? 1 : 0
  vpc_id               = aws_vpc.this.id
  availability_zone_id = local.zones["az1"]
  cidr_block           = cidrsubnet(var.vpc_cidr, 8, 0)
  tags                 = { Name = "${local.project}-nat" }
}

resource "aws_route_table" "public" {
  count  = var.nat_enabled ? 1 : 0
  vpc_id = aws_vpc.this.id
  tags   = { Name = "${local.project}-nat" }
}

resource "aws_route" "public_out" {
  count                  = var.nat_enabled ? 1 : 0
  route_table_id         = aws_route_table.public[0].id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.this[0].id
}

resource "aws_route_table_association" "public" {
  count          = var.nat_enabled ? 1 : 0
  subnet_id      = aws_subnet.public[0].id
  route_table_id = aws_route_table.public[0].id
}

resource "aws_eip" "nat" {
  count  = var.nat_enabled ? 1 : 0
  domain = "vpc"
  tags   = { Name = "${local.project}-nat" }
}

resource "aws_nat_gateway" "this" {
  count         = var.nat_enabled ? 1 : 0
  allocation_id = aws_eip.nat[0].id
  subnet_id     = aws_subnet.public[0].id
  depends_on    = [aws_route.public_out]
  tags          = { Name = local.project }
}

resource "aws_route" "private_out" {
  count                  = var.nat_enabled ? 1 : 0
  route_table_id         = aws_route_table.private.id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.this[0].id
}

# ---------- private access to AWS services ----------
resource "aws_vpc_endpoint" "s3" { # gateway type, no hourly charge
  vpc_id            = aws_vpc.this.id
  service_name      = "com.amazonaws.${var.region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [aws_route_table.private.id]
  tags              = { Name = "${local.project}-s3" }
}

resource "aws_security_group" "endpoints" {
  name        = "${local.project}-endpoints"
  description = "HTTPS from lab hosts to the interface endpoints"
  vpc_id      = aws_vpc.this.id
  tags        = { Name = "${local.project}-endpoints" }
}

# Each host joins this group. Endpoints accept traffic from the group, not from an address range.
resource "aws_security_group" "hosts" {
  name        = "${local.project}-hosts"
  description = "Every lab host. No inbound rules here."
  vpc_id      = aws_vpc.this.id
  tags        = { Name = "${local.project}-hosts" }
}

resource "aws_vpc_security_group_ingress_rule" "endpoints_https" {
  security_group_id            = aws_security_group.endpoints.id
  description                  = "HTTPS from lab hosts"
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  referenced_security_group_id = aws_security_group.hosts.id
  tags                         = { Name = "${local.project}-endpoints-https" }
}

resource "aws_vpc_security_group_egress_rule" "hosts_endpoints" {
  security_group_id            = aws_security_group.hosts.id
  description                  = "HTTPS to the interface endpoints"
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  referenced_security_group_id = aws_security_group.endpoints.id
  tags                         = { Name = "${local.project}-hosts-endpoints" }
}

resource "aws_vpc_security_group_egress_rule" "hosts_s3" {
  security_group_id = aws_security_group.hosts.id
  description       = "HTTPS to S3 through the gateway endpoint"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  prefix_list_id    = aws_vpc_endpoint.s3.prefix_list_id
  tags              = { Name = "${local.project}-hosts-s3" }
}

# Outbound web access exists only while NAT is on.
resource "aws_vpc_security_group_egress_rule" "hosts_packages" {
  count             = var.nat_enabled ? 1 : 0
  security_group_id = aws_security_group.hosts.id
  description       = "HTTPS to package repositories through NAT"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = "0.0.0.0/0"
  tags              = { Name = "${local.project}-hosts-packages" }
}

resource "aws_vpc_endpoint" "interface" {
  for_each            = var.endpoints_enabled ? var.interface_endpoints : toset([])
  vpc_id              = aws_vpc.this.id
  service_name        = "com.amazonaws.${var.region}.${each.value}"
  vpc_endpoint_type   = "Interface"
  private_dns_enabled = true
  subnet_ids          = [for s in aws_subnet.private : s.id]
  security_group_ids  = [aws_security_group.endpoints.id]
  tags                = { Name = "${local.project}-${each.value}" }
}

# ---------- secrets ----------
# Containers only. Values are written later by a script, so they never enter Terraform state.
# The RDS master password is not here: RDS manages it.
resource "aws_secretsmanager_secret" "this" {
  for_each                = var.secret_names
  name                    = "${local.project}/${each.value}"
  description             = "${local.project} ${each.value}"
  kms_key_id              = var.data_kms_key_arn
  recovery_window_in_days = var.secret_recovery_days
}
