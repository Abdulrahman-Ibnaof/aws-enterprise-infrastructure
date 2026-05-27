# modules/monitoring/main.tf

locals {
  name = "${var.project_name}-${var.environment}"
}

# ── SNS Topic for Alarms ──────────────────────────────────────────────────────
resource "aws_sns_topic" "alarms" {
  name              = "sns-alarms-${local.name}"
  kms_master_key_id = "alias/aws/sns"
  tags              = { Name = "sns-alarms-${local.name}" }
}

resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.alarms.arn
  protocol  = "email"
  endpoint  = var.alarm_email
}

# ── CloudWatch Log Groups ─────────────────────────────────────────────────────
resource "aws_cloudwatch_log_group" "app" {
  name              = "/app/${local.name}"
  retention_in_days = var.retention_days
  tags              = { Name = "lg-app-${local.name}" }
}

resource "aws_cloudwatch_log_group" "k8s" {
  name              = "/kubernetes/${local.name}"
  retention_in_days = var.retention_days
  tags              = { Name = "lg-k8s-${local.name}" }
}

# ── CloudWatch Dashboard ──────────────────────────────────────────────────────
resource "aws_cloudwatch_dashboard" "main" {
  dashboard_name = "dash-${local.name}"

  dashboard_body = jsonencode({
    widgets = [
      {
        type       = "metric"
        x          = 0; y = 0; width = 12; height = 6
        properties = {
          title   = "EKS — Node CPU Utilization"
          metrics = [["AWS/EKS", "node_cpu_utilization", "ClusterName", var.eks_cluster_name]]
          period  = 300; stat = "Average"; view = "timeSeries"
          region  = var.aws_region
        }
      },
      {
        type       = "metric"
        x          = 12; y = 0; width = 12; height = 6
        properties = {
          title   = "EKS — Node Memory Utilization"
          metrics = [["AWS/EKS", "node_memory_utilization", "ClusterName", var.eks_cluster_name]]
          period  = 300; stat = "Average"; view = "timeSeries"
          region  = var.aws_region
        }
      },
      {
        type       = "metric"
        x          = 0; y = 6; width = 12; height = 6
        properties = {
          title  = "RDS Aurora — CPU"
          metrics = [["AWS/RDS", "CPUUtilization", "DBClusterIdentifier", "aurora-${local.name}"]]
          period = 300; stat = "Average"; view = "timeSeries"
          region = var.aws_region
        }
      },
      {
        type       = "metric"
        x          = 12; y = 6; width = 12; height = 6
        properties = {
          title  = "RDS Aurora — Connections"
          metrics = [["AWS/RDS", "DatabaseConnections", "DBClusterIdentifier", "aurora-${local.name}"]]
          period = 60; stat = "Sum"; view = "timeSeries"
          region = var.aws_region
        }
      }
    ]
  })
}

# ── EKS Control Plane Alarms ──────────────────────────────────────────────────
resource "aws_cloudwatch_metric_alarm" "eks_api_errors" {
  alarm_name          = "alarm-eks-api-errors-${local.name}"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "apiserver_request_total"
  namespace           = "ContainerInsights"
  period              = 300
  statistic           = "Sum"
  threshold           = 50
  alarm_description   = "High EKS API server error rate"
  alarm_actions       = [aws_sns_topic.alarms.arn]

  dimensions = {
    ClusterName = var.eks_cluster_name
  }

  tags = { Name = "alarm-eks-api-${local.name}" }
}

# ── Amazon Managed Grafana ────────────────────────────────────────────────────
resource "aws_iam_role" "grafana" {
  name = "role-grafana-${local.name}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "grafana.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "grafana_cloudwatch" {
  role       = aws_iam_role.grafana.name
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchReadOnlyAccess"
}

resource "aws_grafana_workspace" "main" {
  name                     = "grafana-${local.name}"
  description              = "Managed Grafana for ${local.name}"
  account_access_type      = "CURRENT_ACCOUNT"
  authentication_providers = ["AWS_SSO"]
  permission_type          = "SERVICE_MANAGED"
  role_arn                 = aws_iam_role.grafana.arn
  data_sources             = ["CLOUDWATCH", "PROMETHEUS", "XRAY"]

  tags = { Name = "grafana-${local.name}" }
}

# ── AWS Config ────────────────────────────────────────────────────────────────
resource "aws_s3_bucket" "config" {
  bucket = "s3-config-${local.name}-${var.account_id}"
  tags   = { Name = "s3-config-${local.name}" }
}

resource "aws_s3_bucket_public_access_block" "config" {
  bucket                  = aws_s3_bucket.config.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_config_configuration_recorder" "main" {
  name     = "config-recorder-${local.name}"
  role_arn = aws_iam_role.config.arn

  recording_group {
    all_supported                 = true
    include_global_resource_types = true
  }
}

resource "aws_iam_role" "config" {
  name = "role-config-${local.name}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "config.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "config" {
  role       = aws_iam_role.config.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWS_ConfigRole"
}

resource "aws_config_delivery_channel" "main" {
  name           = "config-delivery-${local.name}"
  s3_bucket_name = aws_s3_bucket.config.bucket
  depends_on     = [aws_config_configuration_recorder.main]
}

resource "aws_config_configuration_recorder_status" "main" {
  name       = aws_config_configuration_recorder.main.name
  is_enabled = true
  depends_on = [aws_config_delivery_channel.main]
}
