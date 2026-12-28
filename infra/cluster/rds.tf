# RDS PostgreSQL: the application database. It publishes sites, device_models and devices, and
# the TimescaleDB cluster subscribes. Telemetry never passes through here.
locals {
  rds_name    = "${local.project}-app"
  rds_disk_gb = 20
}

resource "aws_db_subnet_group" "app" {
  count       = var.rds_enabled ? 1 : 0
  name        = local.rds_name
  description = "Private subnets of ${local.project}"
  subnet_ids  = [for z in local.zones : local.subnets[z]]
}

resource "aws_db_parameter_group" "app" {
  count       = var.rds_enabled ? 1 : 0
  name        = "${local.rds_name}-pg16"
  family      = "postgres16"
  description = "Logical replication, TLS only, and a cap on WAL kept for slots"
  dynamic "parameter" {
    for_each = {
      "rds.logical_replication" = "1"
      "rds.force_ssl"           = "1"
      # Low on purpose, the same as the cluster, so an overload can be shown with few clients.
      "max_connections" = "100"
    }
    content {
      name         = parameter.key
      value        = parameter.value
      apply_method = "pending-reboot"
    }
  }
  # MB. A stopped subscriber may hold 4 GB of WAL, a fifth of the disk. Past that its slot is
  # dropped and the subscriber must copy the tables again, but the database keeps running.
  parameter {
    name  = "max_slot_wal_keep_size"
    value = "4096"
  }
  # Without this pg_stat_statements keeps the text of ALTER ROLE ... PASSWORD, and pg_monitor can read it.
  parameter {
    name  = "pg_stat_statements.track_utility"
    value = "0"
  }
  parameter {
    name  = "log_min_duration_statement"
    value = "500"
  }
}

resource "aws_db_instance" "app" {
  count          = var.rds_enabled ? 1 : 0
  identifier     = local.rds_name
  engine         = "postgres"
  engine_version = "16.16"
  instance_class = "db.t4g.medium"
  multi_az       = true
  db_name        = "app"
  # No max_allocated_storage: the disk must not grow by itself while D10 measures it.
  allocated_storage = local.rds_disk_gb
  storage_type      = "gp3"
  storage_encrypted = true
  kms_key_id        = var.data_kms_key_arn

  username                            = "sutaadmin"
  manage_master_user_password         = true
  master_user_secret_kms_key_id       = var.data_kms_key_arn
  iam_database_authentication_enabled = true

  db_subnet_group_name   = aws_db_subnet_group.app[0].name
  parameter_group_name   = aws_db_parameter_group.app[0].name
  vpc_security_group_ids = [aws_security_group.this["rds"].id]
  publicly_accessible    = false
  ca_cert_identifier     = "rds-ca-rsa2048-g1"

  backup_retention_period    = 7
  backup_window              = "03:00-03:30"
  maintenance_window         = "sun:04:00-sun:04:30"
  auto_minor_version_upgrade = false
  copy_tags_to_snapshot      = true
  apply_immediately          = true
  # A lab that is torn down. Production would set deletion protection and a final snapshot.
  deletion_protection      = false
  skip_final_snapshot      = true
  delete_automated_backups = true
}

# ---------- RDS Proxy, for the application only ----------
# Replication and migrations go straight to the database, they need a session of their own.
resource "aws_db_proxy" "app" {
  count                  = var.rds_enabled && var.proxy_enabled ? 1 : 0
  name                   = local.rds_name
  engine_family          = "POSTGRESQL"
  role_arn               = var.rds_proxy_role_arn
  default_auth_scheme    = "IAM_AUTH" # tokens on both sides, so there is no secret to store
  require_tls            = true
  idle_client_timeout    = 300
  vpc_subnet_ids         = [for z in local.zones : local.subnets[z]]
  vpc_security_group_ids = [aws_security_group.this["prx"].id]
}

resource "aws_db_proxy_default_target_group" "app" {
  count         = length(aws_db_proxy.app)
  db_proxy_name = aws_db_proxy.app[0].name
  connection_pool_config {
    max_connections_percent      = 50 # leaves room for replication, migrations and admins
    max_idle_connections_percent = 10
    connection_borrow_timeout    = 30
  }
}

resource "aws_db_proxy_target" "app" {
  count                  = length(aws_db_proxy.app)
  db_proxy_name          = aws_db_proxy.app[0].name
  target_group_name      = aws_db_proxy_default_target_group.app[0].name
  db_instance_identifier = aws_db_instance.app[0].identifier
}

# ---------- alarm ----------
# WAL held by the slowest slot. Fires at 10% of the disk, the slot is dropped at 20%.
# After RDS drops a slot the metric is -1, so a plain "greater than" alarm turns green while
# replication is dead. Seen in drill D10. The expression counts a negative value as a problem too.
resource "aws_cloudwatch_metric_alarm" "slot" {
  count               = var.rds_enabled ? 1 : 0
  alarm_name          = "${local.rds_name}-slot-wal"
  alarm_description   = "The subscriber is behind or stopped, or RDS dropped its slot"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  threshold           = 1
  evaluation_periods  = 1
  treat_missing_data  = "missing"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]
  metric_query {
    id          = "problem"
    label       = "Too much WAL kept, or no usable slot"
    expression  = "IF(lag > ${local.rds_disk_gb * pow(1024, 3) / 10} OR lag < 0, 1, 0)"
    return_data = true
  }
  metric_query {
    id = "lag"
    metric {
      namespace   = "AWS/RDS"
      metric_name = "OldestReplicationSlotLag"
      dimensions  = { DBInstanceIdentifier = aws_db_instance.app[0].identifier }
      stat        = "Maximum"
      period      = 60
    }
  }
}
