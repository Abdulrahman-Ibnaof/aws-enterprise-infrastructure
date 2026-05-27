# environments/prod/terraform.tfvars
# Production — us-east-1

project_name = "myapp"
environment  = "prod"
aws_region   = "us-east-1"
dr_region    = "us-west-2"

kubernetes_version  = "1.29"
log_retention_days  = 90
enable_nat_gateway  = true
alarm_email         = "platform-team@example.com"

vpc_cidr         = "10.0.0.0/16"
private_subnets  = ["10.0.0.0/19", "10.0.32.0/19", "10.0.64.0/19"]
public_subnets   = ["10.0.128.0/20", "10.0.144.0/20", "10.0.160.0/20"]
database_subnets = ["10.0.192.0/21", "10.0.200.0/21", "10.0.208.0/21"]
intra_subnets    = ["10.0.216.0/24", "10.0.217.0/24", "10.0.218.0/24"]

node_groups = {
  system = {
    instance_types = ["m6i.large"]
    capacity_type  = "ON_DEMAND"
    min_size       = 3
    max_size       = 6
    desired_size   = 3
    disk_size_gb   = 50
    labels         = { role = "system" }
  }
  workload = {
    instance_types = ["m6i.2xlarge", "m6a.2xlarge", "m5.2xlarge"]
    capacity_type  = "ON_DEMAND"
    min_size       = 3
    max_size       = 30
    desired_size   = 5
    disk_size_gb   = 100
    labels         = { role = "workload" }
  }
  spot = {
    instance_types = ["m6i.4xlarge", "m6a.4xlarge", "m5.4xlarge", "m5a.4xlarge"]
    capacity_type  = "SPOT"
    min_size       = 0
    max_size       = 50
    desired_size   = 0
    disk_size_gb   = 100
    labels = {
      role                            = "spot"
      "kubernetes.io/lifecycle"       = "spot"
    }
    taints = [{
      key    = "kubernetes.io/lifecycle"
      value  = "spot"
      effect = "NO_SCHEDULE"
    }]
  }
}

db_config = {
  engine_version      = "15.4"
  instance_class      = "db.serverless"
  instance_count      = 3
  database_name       = "appdb"
  backup_window       = "03:00-04:00"
  maintenance_window  = "Mon:04:00-Mon:05:00"
  backup_retention    = 35
  skip_final_snapshot = false
  databases           = ["appdb", "analyticsdb", "auditdb"]
}
