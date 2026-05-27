# environments/dev/terraform.tfvars
# Development — cost-optimized single NAT Gateway

project_name = "myapp"
environment  = "dev"
aws_region   = "us-east-1"
dr_region    = "us-west-2"

kubernetes_version  = "1.29"
log_retention_days  = 14
enable_nat_gateway  = true
alarm_email         = "dev-team@example.com"

vpc_cidr         = "10.1.0.0/16"
private_subnets  = ["10.1.0.0/19", "10.1.32.0/19", "10.1.64.0/19"]
public_subnets   = ["10.1.128.0/20", "10.1.144.0/20", "10.1.160.0/20"]
database_subnets = ["10.1.192.0/21", "10.1.200.0/21", "10.1.208.0/21"]
intra_subnets    = ["10.1.216.0/24", "10.1.217.0/24", "10.1.218.0/24"]

node_groups = {
  system = {
    instance_types = ["t3.medium"]
    capacity_type  = "SPOT"
    min_size       = 1
    max_size       = 3
    desired_size   = 2
    disk_size_gb   = 30
    labels         = { role = "system" }
  }
}

db_config = {
  engine_version      = "15.4"
  instance_class      = "db.serverless"
  instance_count      = 1
  database_name       = "appdb"
  backup_window       = "03:00-04:00"
  maintenance_window  = "Mon:04:00-Mon:05:00"
  backup_retention    = 7
  skip_final_snapshot = true
  databases           = ["appdb"]
}
