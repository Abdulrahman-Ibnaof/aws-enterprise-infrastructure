variable "project_name"     { type = string }
variable "environment"      { type = string }
variable "aws_region"       { type = string }
variable "account_id"       { type = string }
variable "vpc_id"           { type = string }
variable "eks_cluster_name" { type = string }
variable "eks_cluster_arn"  { type = string }
variable "alarm_email"      { type = string }
variable "retention_days"   { type = number; default = 90 }
