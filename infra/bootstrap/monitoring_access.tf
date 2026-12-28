# Stage 6 access: the alert topic, and what the monitoring servers may do.
locals {
  topic_arn = "arn:aws:sns:${var.region}:${var.account_id}:${local.project}-alerts"
}

data "aws_iam_policy_document" "deploy_monitoring" {
  statement {
    sid = "AlertTopic"
    actions = [
      "sns:CreateTopic", "sns:DeleteTopic", "sns:GetTopicAttributes", "sns:SetTopicAttributes",
      "sns:TagResource", "sns:UntagResource", "sns:ListTagsForResource", "sns:ListSubscriptionsByTopic",
      "sns:Subscribe",
    ]
    resources = [local.topic_arn]
  }
  statement {
    sid       = "AlertSubscription" # these calls name a subscription, not the topic
    actions   = ["sns:GetSubscriptionAttributes", "sns:SetSubscriptionAttributes", "sns:Unsubscribe"]
    resources = ["${local.topic_arn}:*", local.topic_arn]
  }
}

resource "aws_iam_policy" "deploy_monitoring" {
  name        = "${local.project}-deploy-monitoring"
  description = "Alert topic part of the ${local.project} deploy role"
  policy      = data.aws_iam_policy_document.deploy_monitoring.json
}

resource "aws_iam_role_policy_attachment" "deploy_monitoring" {
  role       = aws_iam_role.deploy.name
  policy_arn = aws_iam_policy.deploy_monitoring.arn
}

# ---------- mon1: send alerts, and tell CloudWatch that Prometheus is alive ----------
data "aws_iam_policy_document" "mon" {
  statement {
    sid       = "SendAlerts"
    actions   = ["sns:Publish"]
    resources = [local.topic_arn]
  }
  statement {
    sid       = "Heartbeat"
    actions   = ["cloudwatch:PutMetricData"]
    resources = ["*"] # this call has no resource, so the namespace limits it
    condition {
      test     = "StringEquals"
      variable = "cloudwatch:namespace"
      values   = [local.project]
    }
  }
}

resource "aws_iam_role_policy" "mon" {
  name   = "monitoring"
  role   = aws_iam_role.host["mon"].id
  policy = data.aws_iam_policy_document.mon.json
}

# ---------- ops1: CPU, memory and disk of RDS exist only in CloudWatch ----------
data "aws_iam_policy_document" "ops_metrics" {
  statement {
    sid       = "ReadMetrics"
    actions   = ["cloudwatch:GetMetricData"]
    resources = ["*"] # numbers only, and AWS offers no narrower rule for this call
  }
}

resource "aws_iam_role_policy" "ops_metrics" {
  name   = "metrics"
  role   = aws_iam_role.host["ops"].id
  policy = data.aws_iam_policy_document.ops_metrics.json
}
