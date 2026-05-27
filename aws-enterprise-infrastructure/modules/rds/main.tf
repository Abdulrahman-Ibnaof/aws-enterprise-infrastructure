# modules/rds/main.tf

locals {
  name = "${var.project_name}-${var.environment}"
}

# ── Security Group ────────────────────────────────────────────────────────────
resource "aws_security_group" "rds" {
  name        = "sg-rds-${local.name}"
  description = "Security group for Aurora PostgreSQL cluster"
  vpc_id      = var.vpc_id

  ingress {
    description     = "PostgreSQL from EKS nodes"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [var.eks_sg_id]
  }

  tags = { Name = "sg-rds-${local.name}" }
}

# ── Enhanced Monitoring Role ───────────────────────────────────────────────────
resource "aws_iam_role" "rds_monitoring" {
  name = "role-rds-monitoring-${local.name}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "monitoring.rds.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "rds_monitoring" {
  role       = aws_iam_role.rds_monitoring.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonRDSEnhancedMonitoringRole"
}

# ── Aurora Cluster Parameter Group ────────────────────────────────────────────
resource "aws_rds_cluster_parameter_group" "main" {
  name        = "cpg-aurora-pg-${local.name}"
  family      = "aurora-postgresql15"
  description = "Aurora PostgreSQL cluster params for ${local.name}"

  parameter {
    name  = "log_statement"
    value = "ddl"
  }
  parameter {
    name  = "log_min_duration_statement"
    value = "1000"
  }
  parameter {
    name  = "log_connections"
    value = "1"
  }
  parameter {
    name  = "log_disconnections"
    value = "1"
  }
  parameter {
    name  = "shared_preload_libraries"
    value = "pg_stat_statements,auto_explain"
  }
  parameter {
    name  = "ssl"
    value = "1"
  }
}

resource "aws_db_parameter_group" "main" {
  name   = "pg-aurora-pg-${local.name}"
  family = "aurora-postgresql15"

  parameter {
    name  = "log_rotation_age"
    value = "1440"
  }
}

# ── Subnet Group ──────────────────────────────────────────────────────────────
resource "aws_db_subnet_group" "main" {
  name        = "dbsg-${local.name}"
  description = "Aurora subnet group for ${local.name}"
  subnet_ids  = var.database_subnet_ids
  tags        = { Name = "dbsg-${local.name}" }
}

# ── Aurora PostgreSQL Cluster ─────────────────────────────────────────────────
resource "aws_rds_cluster" "main" {
  cluster_identifier              = "aurora-${local.name}"
  engine                          = "aurora-postgresql"
  engine_version                  = var.db_config.engine_version
  database_name                   = var.db_config.database_name
  master_username                 = "dbadmin"
  manage_master_user_password     = true
  master_user_secret_kms_key_id   = var.kms_key_arn
  db_subnet_group_name            = aws_db_subnet_group.main.name
  db_cluster_parameter_group_name = aws_rds_cluster_parameter_group.main.name
  vpc_security_group_ids          = [aws_security_group.rds.id]

  # Encryption
  storage_encrypted = true
  kms_key_id        = var.kms_key_arn

  # Backup
  backup_retention_period      = var.db_config.backup_retention
  preferred_backup_window      = var.db_config.backup_window
  preferred_maintenance_window = var.db_config.maintenance_window
  skip_final_snapshot          = var.db_config.skip_final_snapshot
  final_snapshot_identifier    = var.db_config.skip_final_snapshot ? null : "final-${local.name}-${formatdate("YYYY-MM-DD", timestamp())}"
  copy_tags_to_snapshot        = true

  # Availability
  deletion_protection = var.environment == "prod"

  # Logging
  enabled_cloudwatch_logs_exports = ["postgresql"]

  # Serverless v2 scaling config (auto-scaling capacity)
  serverlessv2_scaling_configuration {
    min_capacity = var.environment == "prod" ? 2 : 0.5
    max_capacity = var.environment == "prod" ? 64 : 8
  }

  tags = { Name = "aurora-${local.name}" }

  lifecycle {
    ignore_changes = [master_password, final_snapshot_identifier]
  }
}

# ── Aurora Instances ──────────────────────────────────────────────────────────
resource "aws_rds_cluster_instance" "instances" {
  count = var.db_config.instance_count

  identifier              = "aurora-${local.name}-${count.index + 1}"
  cluster_identifier      = aws_rds_cluster.main.id
  instance_class          = "db.serverless"
  engine                  = aws_rds_cluster.main.engine
  engine_version          = aws_rds_cluster.main.engine_version
  db_parameter_group_name = aws_db_parameter_group.main.name

  # Monitoring
  monitoring_interval          = 60
  monitoring_role_arn          = aws_iam_role.rds_monitoring.arn
  performance_insights_enabled = true
  performance_insights_kms_key_id    = var.kms_key_arn
  performance_insights_retention_period = var.environment == "prod" ? 731 : 7

  auto_minor_version_upgrade = true

  tags = {
    Name = "aurora-instance-${local.name}-${count.index + 1}"
    Role = count.index == 0 ? "writer" : "reader"
  }
}

# ── CloudWatch Alarms for RDS ─────────────────────────────────────────────────
resource "aws_cloudwatch_metric_alarm" "rds_cpu" {
  alarm_name          = "alarm-rds-cpu-${local.name}"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "CPUUtilization"
  namespace           = "AWS/RDS"
  period              = 300
  statistic           = "Average"
  threshold           = 80
  alarm_description   = "Aurora CPU > 80% for 10 minutes"
  alarm_actions       = [var.sns_topic_arn]

  dimensions = {
    DBClusterIdentifier = aws_rds_cluster.main.cluster_identifier
  }

  tags = { Name = "alarm-rds-cpu-${local.name}" }
}

resource "aws_cloudwatch_metric_alarm" "rds_connections" {
  alarm_name          = "alarm-rds-connections-${local.name}"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "DatabaseConnections"
  namespace           = "AWS/RDS"
  period              = 60
  statistic           = "Sum"
  threshold           = 900
  alarm_description   = "Aurora connections > 900"
  alarm_actions       = [var.sns_topic_arn]

  dimensions = {
    DBClusterIdentifier = aws_rds_cluster.main.cluster_identifier
  }

  tags = { Name = "alarm-rds-conn-${local.name}" }
}
