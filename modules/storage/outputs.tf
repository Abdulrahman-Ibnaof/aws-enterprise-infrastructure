output "assets_bucket_id"      { value = aws_s3_bucket.assets.id }
output "assets_bucket_arn"     { value = aws_s3_bucket.assets.arn }
output "backups_bucket_id"     { value = aws_s3_bucket.backups.id }
output "ecr_repository_url"    { value = aws_ecr_repository.app.repository_url }
output "ecr_repository_arn"    { value = aws_ecr_repository.app.arn }
