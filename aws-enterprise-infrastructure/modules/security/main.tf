# modules/security/main.tf

locals {
  name = "${var.project_name}-${var.environment}"
}

# ── KMS Customer Managed Key ──────────────────────────────────────────────────
data "aws_iam_policy_document" "kms_key_policy" {
  # Root account always has full access
  statement {
    sid     = "EnableRootAccess"
    effect  = "Allow"
    actions = ["kms:*"]
    resources = ["*"]
    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${var.account_id}:root"]
    }
  }

  # Admin role can manage the key
  dynamic "statement" {
    for_each = var.admin_role_arn != "" ? [1] : []
    content {
      sid    = "AllowAdminRole"
      effect = "Allow"
      actions = [
        "kms:Create*", "kms:Describe*", "kms:Enable*", "kms:List*",
        "kms:Put*", "kms:Update*", "kms:Revoke*", "kms:Disable*",
        "kms:Get*", "kms:Delete*", "kms:ScheduleKeyDeletion", "kms:CancelKeyDeletion"
      ]
      resources = ["*"]
      principals {
        type        = "AWS"
        identifiers = [var.admin_role_arn]
      }
    }
  }

  # AWS services can use the key
  statement {
    sid    = "AllowAWSServices"
    effect = "Allow"
    actions = [
      "kms:Decrypt", "kms:GenerateDataKey*", "kms:Encrypt",
      "kms:ReEncrypt*", "kms:DescribeKey"
    ]
    resources = ["*"]
    principals {
      type = "Service"
      identifiers = [
        "eks.amazonaws.com",
        "rds.amazonaws.com",
        "s3.amazonaws.com",
        "secretsmanager.amazonaws.com",
        "logs.${var.aws_region}.amazonaws.com",
      ]
    }
  }
}

resource "aws_kms_key" "main" {
  description              = "CMK for ${local.name} — EKS, RDS, S3, Secrets"
  deletion_window_in_days  = 30
  enable_key_rotation      = true
  multi_region             = true
  policy                   = data.aws_iam_policy_document.kms_key_policy.json

  tags = { Name = "kms-${local.name}" }
}

resource "aws_kms_alias" "main" {
  name          = "alias/${local.name}"
  target_key_id = aws_kms_key.main.key_id
}

# ── Secrets Manager — DB master password ─────────────────────────────────────
resource "aws_secretsmanager_secret" "db_master" {
  name                    = "${local.name}/db/master-password"
  description             = "Aurora master password for ${local.name}"
  kms_key_id              = aws_kms_key.main.arn
  recovery_window_in_days = 30

  tags = { Name = "secret-db-${local.name}" }
}

resource "random_password" "db_master" {
  length           = 32
  special          = true
  override_special = "!#$%&*()-_=+[]<>:?"
}

resource "aws_secretsmanager_secret_version" "db_master" {
  secret_id = aws_secretsmanager_secret.db_master.id
  secret_string = jsonencode({
    username = "dbadmin"
    password = random_password.db_master.result
    engine   = "aurora-postgresql"
    host     = "PLACEHOLDER"
    port     = 5432
    dbname   = "appdb"
  })

  lifecycle {
    ignore_changes = [secret_string]
  }
}

# ── GuardDuty ─────────────────────────────────────────────────────────────────
resource "aws_guardduty_detector" "main" {
  enable = true

  datasources {
    s3_logs {
      enable = true
    }
    kubernetes {
      audit_logs {
        enable = true
      }
    }
    malware_protection {
      scan_ec2_instance_with_findings {
        ebs_volumes {
          enable = true
        }
      }
    }
  }

  tags = { Name = "guardduty-${local.name}" }
}

# ── Security Hub ──────────────────────────────────────────────────────────────
resource "aws_securityhub_account" "main" {}

resource "aws_securityhub_standards_subscription" "cis" {
  standards_arn = "arn:aws:securityhub:::ruleset/cis-aws-foundations-benchmark/v/1.4.0"
  depends_on    = [aws_securityhub_account.main]
}

resource "aws_securityhub_standards_subscription" "aws_foundational" {
  standards_arn = "arn:aws:securityhub:${var.aws_region}::standards/aws-foundational-security-best-practices/v/1.0.0"
  depends_on    = [aws_securityhub_account.main]
}

# ── IAM Password Policy ───────────────────────────────────────────────────────
resource "aws_iam_account_password_policy" "strict" {
  minimum_password_length        = 16
  require_lowercase_characters   = true
  require_numbers                = true
  require_uppercase_characters   = true
  require_symbols                = true
  allow_users_to_change_password = true
  password_reuse_prevention      = 24
  max_password_age               = 90
}

# ── S3 Account-level Block Public Access ──────────────────────────────────────
resource "aws_s3_account_public_access_block" "main" {
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}
