# Cluster: three database servers, three etcd servers and an internal load balancer.
# Applied through the dbre-lab-deploy role. Reads the network from the foundations state.
terraform {
  required_version = ">= 1.17.0, < 2.0.0"
  required_providers {
    aws = { source = "hashicorp/aws", version = "6.75.0" }
  }
  backend "s3" {
    key          = "cluster/terraform.tfstate"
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
    session_name = "${var.project}-cluster"
  }
  default_tags { tags = local.tags }
}

locals {
  project = var.project
  tags    = { Project = local.project, ManagedBy = "terraform", Stack = "cluster" }
  zones   = ["az1", "az2", "az4"]
  # pg1 and etcd1 share zone az1, and so on, so losing a zone loses one of each.
  db_nodes   = { for i, z in local.zones : "pg${i + 1}" => z }
  etcd_nodes = { for i, z in local.zones : "etcd${i + 1}" => z }
  ports      = { rw = 5000, ro = 5001 }
}

data "terraform_remote_state" "foundations" {
  backend = "s3"
  config = {
    bucket      = var.state_bucket
    key         = "foundations/terraform.tfstate"
    region      = var.region
    profile     = var.aws_profile
    assume_role = { role_arn = var.deploy_role_arn }
  }
}

locals {
  net     = data.terraform_remote_state.foundations.outputs
  subnets = local.net.private_subnet_ids
}

# SSH runs only inside a Session Manager tunnel. No security group opens port 22.
resource "aws_key_pair" "lab" {
  key_name   = local.project
  public_key = file(var.ssh_public_key_file)
}

# ---------- firewall groups ----------
resource "aws_security_group" "this" {
  for_each = {
    db   = "Database servers"
    etcd = "etcd servers"
    lb   = "Load balancer in front of the database"
    ops  = "Operations server: RDS setup and drill clients"
    rds  = "RDS PostgreSQL"
    prx  = "RDS Proxy"
    mon  = "Monitoring server"
  }
  name        = "${local.project}-${each.key}"
  description = each.value
  vpc_id      = local.net.vpc_id
  tags        = { Name = "${local.project}-${each.key}" }
}

locals {
  # from -> to, port, reason. Every rule is written once and creates both directions.
  flows = {
    db_postgres  = { from = "db", to = "db", port = 5432, why = "Replication and pg_rewind" }
    db_patroni   = { from = "db", to = "db", port = 8008, why = "Patroni failsafe checks" }
    db_backup    = { from = "db", to = "db", port = 8432, why = "pgBackRest between the databases" }
    db_etcd      = { from = "db", to = "etcd", port = 2379, why = "Patroni to etcd" }
    etcd_client  = { from = "etcd", to = "etcd", port = 2379, why = "Cluster-wide health checks" }
    etcd_peer    = { from = "etcd", to = "etcd", port = 2380, why = "etcd members" }
    lb_postgres  = { from = "lb", to = "db", port = 5432, why = "Load balancer to PostgreSQL" }
    lb_patroni   = { from = "lb", to = "db", port = 8008, why = "Load balancer health checks" }
    db_lb_write  = { from = "db", to = "lb", port = 5000, why = "Drill client, read-write" }
    db_lb_read   = { from = "db", to = "lb", port = 5001, why = "Drill client, read-only" }
    etc_lb_write = { from = "etcd", to = "lb", port = 5000, why = "Drill client off the database hosts" }
    etc_postgres = { from = "etcd", to = "db", port = 5432, why = "Drill client, straight to the databases" }
    etc_pooler   = { from = "etcd", to = "db", port = 6432, why = "Drill client through PgBouncer" }
    ops_rds      = { from = "ops", to = "rds", port = 5432, why = "Setup, migrations and drill client" }
    ops_proxy    = { from = "ops", to = "prx", port = 5432, why = "Application client through RDS Proxy" }
    proxy_rds    = { from = "prx", to = "rds", port = 5432, why = "RDS Proxy to the database" }
    db_rds       = { from = "db", to = "rds", port = 5432, why = "Logical replication, subscriber to publisher" }
    ops_pooler   = { from = "ops", to = "db", port = 6432, why = "Live data feed and canary, through PgBouncer" }
    mon_db_node  = { from = "mon", to = "db", port = 9100, why = "Metrics: server" }
    mon_db_pg    = { from = "mon", to = "db", port = 9187, why = "Metrics: PostgreSQL" }
    mon_db_pool  = { from = "mon", to = "db", port = 9127, why = "Metrics: PgBouncer" }
    mon_patroni  = { from = "mon", to = "db", port = 8008, why = "Metrics: Patroni" }
    mon_etc_node = { from = "mon", to = "etcd", port = 9100, why = "Metrics: server" }
    mon_etcd     = { from = "mon", to = "etcd", port = 2379, why = "Metrics: etcd" }
    mon_ops_node = { from = "mon", to = "ops", port = 9100, why = "Metrics: server, live feed and canary" }
    mon_ops_pg   = { from = "mon", to = "ops", port = 9187, why = "Metrics: RDS PostgreSQL" }
    etc_lb_read  = { from = "etcd", to = "lb", port = 5001, why = "Drill client off the database hosts" }
  }
}

resource "aws_vpc_security_group_ingress_rule" "flow" {
  for_each                     = local.flows
  security_group_id            = aws_security_group.this[each.value.to].id
  referenced_security_group_id = aws_security_group.this[each.value.from].id
  ip_protocol                  = "tcp"
  from_port                    = each.value.port
  to_port                      = each.value.port
  description                  = each.value.why
  tags                         = { Name = "${local.project}-${each.key}" }
}

resource "aws_vpc_security_group_egress_rule" "flow" {
  for_each                     = local.flows
  security_group_id            = aws_security_group.this[each.value.from].id
  referenced_security_group_id = aws_security_group.this[each.value.to].id
  ip_protocol                  = "tcp"
  from_port                    = each.value.port
  to_port                      = each.value.port
  description                  = each.value.why
  tags                         = { Name = "${local.project}-${each.key}" }
}

# ---------- servers ----------
locals {
  servers = merge(
    { for n, z in local.db_nodes : n => { zone = z, kind = "db", type = var.db_instance_type, root_gb = 20 } },
    { for n, z in local.etcd_nodes : n => { zone = z, kind = "etcd", type = var.etcd_instance_type, root_gb = 12 } },
    var.ops_enabled ? { ops1 = { zone = "az1", kind = "ops", type = var.ops_instance_type, root_gb = 12 } } : {},
    var.mon_enabled ? { mon1 = { zone = "az2", kind = "mon", type = var.mon_instance_type, root_gb = 20 } } : {},
  )
  disks = merge([
    for n, z in local.db_nodes : {
      "${n}-data" = { node = n, zone = z, gb = var.data_gb, device = "/dev/sdf" }
      "${n}-wal"  = { node = n, zone = z, gb = var.wal_gb, device = "/dev/sdg" }
    }
  ]...)
}

resource "aws_instance" "this" {
  for_each               = local.servers
  ami                    = var.ami_id
  instance_type          = each.value.type
  subnet_id              = local.subnets[each.value.zone]
  key_name               = aws_key_pair.lab.key_name
  iam_instance_profile   = "${local.project}-host-${each.value.kind}"
  vpc_security_group_ids = [local.net.hosts_security_group_id, aws_security_group.this[each.value.kind].id]

  associate_public_ip_address = false
  user_data_replace_on_change = true
  user_data                   = file("${path.module}/first-boot.sh")

  # Standard credits: a busy server slows down instead of adding to the bill.
  credit_specification { cpu_credits = "standard" }
  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }
  root_block_device {
    volume_size = each.value.root_gb
    volume_type = "gp3"
    encrypted   = true
    kms_key_id  = var.data_kms_key_arn
    tags        = merge(local.tags, { Name = "${each.key}-root" })
  }
  tags = { Name = each.key, Role = each.value.kind }
}

resource "aws_ebs_volume" "this" {
  for_each          = local.disks
  availability_zone = aws_instance.this[each.value.node].availability_zone
  size              = each.value.gb
  type              = "gp3"
  encrypted         = true
  kms_key_id        = var.data_kms_key_arn
  tags              = { Name = each.key }
}

resource "aws_volume_attachment" "this" {
  for_each    = local.disks
  device_name = each.value.device
  volume_id   = aws_ebs_volume.this[each.key].id
  instance_id = aws_instance.this[each.value.node].id
}

# ---------- load balancer ----------
resource "aws_lb" "db" {
  count                            = var.load_balancer_enabled ? 1 : 0
  name                             = local.project
  internal                         = true
  load_balancer_type               = "network"
  security_groups                  = [aws_security_group.this["lb"].id]
  subnets                          = [for z in local.zones : local.subnets[z]]
  enable_cross_zone_load_balancing = true
}

# Patroni answers 200 on /primary only on the leader, and on /replica only on a standby.
resource "aws_lb_target_group" "db" {
  for_each               = var.load_balancer_enabled ? { rw = "/primary", ro = "/replica" } : {}
  name                   = "${local.project}-${each.key}"
  port                   = 5432
  protocol               = "TCP"
  vpc_id                 = local.net.vpc_id
  preserve_client_ip     = false
  connection_termination = true
  deregistration_delay   = 0
  health_check {
    protocol            = "HTTPS" # Patroni answers only over TLS
    port                = 8008
    path                = each.value
    matcher             = "200"
    interval            = 5
    timeout             = 2
    healthy_threshold   = 2
    unhealthy_threshold = 2
  }
  target_health_state { enable_unhealthy_connection_termination = true }
}

resource "aws_lb_target_group_attachment" "db" {
  for_each = var.load_balancer_enabled ? {
    for pair in setproduct(["rw", "ro"], keys(local.db_nodes)) : "${pair[0]}-${pair[1]}" => pair
  } : {}
  target_group_arn = aws_lb_target_group.db[each.value[0]].arn
  target_id        = aws_instance.this[each.value[1]].id
}

resource "aws_lb_listener" "db" {
  for_each          = var.load_balancer_enabled ? local.ports : {}
  load_balancer_arn = aws_lb.db[0].arn
  port              = each.value
  protocol          = "TCP"
  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.db[each.key].arn
  }
}
