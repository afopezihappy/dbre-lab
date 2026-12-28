# Alerts reach a person through one SNS topic. Alertmanager on mon1 and CloudWatch both send to it.
resource "aws_sns_topic" "alerts" {
  name = "${local.project}-alerts"
}

# AWS sends a confirmation mail first. Nothing is delivered until the owner clicks its link.
resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

# Who watches the monitoring? mon1 reports every minute that Prometheus answers and has fresh data.
# No report is treated as a failure, so this also fires when the whole server is gone.
resource "aws_cloudwatch_metric_alarm" "monitoring" {
  count               = var.mon_enabled ? 1 : 0
  alarm_name          = "${local.project}-monitoring-down"
  alarm_description   = "Prometheus on mon1 is down or has no fresh data. All other alerts are blind."
  namespace           = local.project
  metric_name         = "PrometheusHealthy"
  statistic           = "Minimum"
  period              = 60
  evaluation_periods  = 3
  comparison_operator = "LessThanThreshold"
  threshold           = 1
  treat_missing_data  = "breaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]
}

output "alert_topic" { value = aws_sns_topic.alerts.arn }
