output "sns_topic_arn"       { value = aws_sns_topic.alarms.arn }
output "grafana_endpoint"    { value = aws_grafana_workspace.main.endpoint }
output "app_log_group"       { value = aws_cloudwatch_log_group.app.name }
output "dashboard_name"      { value = aws_cloudwatch_dashboard.main.dashboard_name }
