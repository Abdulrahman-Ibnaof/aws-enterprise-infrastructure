output "kms_key_arn"        { value = aws_kms_key.main.arn }
output "kms_key_id"         { value = aws_kms_key.main.key_id }
output "db_secret_arn"      { value = aws_secretsmanager_secret.db_master.arn }
output "guardduty_id"       { value = aws_guardduty_detector.main.id }
