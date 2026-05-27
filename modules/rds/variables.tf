variable "project_name"        { type = string }
variable "environment"         { type = string }
variable "vpc_id"              { type = string }
variable "database_subnet_ids" { type = list(string) }
variable "eks_sg_id"           { type = string }
variable "kms_key_arn"         { type = string }
variable "secret_kms_key_arn"  { type = string }
variable "sns_topic_arn"       { type = string; default = "" }
variable "db_config" {
  type = object({
    engine_version      = string
    instance_class      = string
    instance_count      = number
    database_name       = string
    backup_window       = string
    maintenance_window  = string
    backup_retention    = number
    skip_final_snapshot = bool
    databases           = list(string)
  })
}
