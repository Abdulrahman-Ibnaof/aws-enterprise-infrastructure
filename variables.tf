variable "project_name" {
  description = "Project identifier used across all resource names and tags"
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]{3,20}$", var.project_name))
    error_message = "project_name must be lowercase, alphanumeric + hyphens, 3–20 chars."
  }
}

variable "environment" {
  description = "Deployment environment"
  type        = string

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of: dev, staging, prod."
  }
}

variable "aws_region" {
  description = "Primary AWS region"
  type        = string
  default     = "us-east-1"
}

variable "dr_region" {
  description = "Disaster-recovery AWS region"
  type        = string
  default     = "us-west-2"
}

variable "kubernetes_version" {
  description = "EKS Kubernetes version"
  type        = string
  default     = "1.29"
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "private_subnets" {
  description = "CIDR blocks for private (workload) subnets — one per AZ"
  type        = list(string)
  default     = ["10.0.0.0/19", "10.0.32.0/19", "10.0.64.0/19"]
}

variable "public_subnets" {
  description = "CIDR blocks for public subnets (ALB, NAT GW) — one per AZ"
  type        = list(string)
  default     = ["10.0.128.0/20", "10.0.144.0/20", "10.0.160.0/20"]
}

variable "database_subnets" {
  description = "CIDR blocks for isolated database subnets — one per AZ"
  type        = list(string)
  default     = ["10.0.192.0/21", "10.0.200.0/21", "10.0.208.0/21"]
}

variable "intra_subnets" {
  description = "Intra (EKS control plane ENIs) — no internet access"
  type        = list(string)
  default     = ["10.0.216.0/24", "10.0.217.0/24", "10.0.218.0/24"]
}

variable "enable_nat_gateway" {
  description = "Deploy NAT Gateway for private subnet egress"
  type        = bool
  default     = true
}

variable "node_groups" {
  description = "EKS managed node group configurations"
  type = map(object({
    instance_types  = list(string)
    capacity_type   = optional(string, "ON_DEMAND")
    min_size        = number
    max_size        = number
    desired_size    = number
    disk_size_gb    = optional(number, 100)
    labels          = optional(map(string), {})
    taints = optional(list(object({
      key    = string
      value  = string
      effect = string
    })), [])
  }))
  default = {
    system = {
      instance_types = ["m6i.large"]
      capacity_type  = "ON_DEMAND"
      min_size       = 2
      max_size       = 4
      desired_size   = 2
      disk_size_gb   = 50
      labels = {
        "role" = "system"
      }
    }
    workload = {
      instance_types = ["m6i.xlarge", "m6a.xlarge", "m5.xlarge"]
      capacity_type  = "ON_DEMAND"
      min_size       = 2
      max_size       = 20
      desired_size   = 3
      disk_size_gb   = 100
      labels = {
        "role" = "workload"
      }
    }
    spot = {
      instance_types = ["m6i.2xlarge", "m6a.2xlarge", "m5.2xlarge", "m5a.2xlarge"]
      capacity_type  = "SPOT"
      min_size       = 0
      max_size       = 30
      desired_size   = 0
      disk_size_gb   = 100
      labels = {
        "role"                                  = "spot"
        "kubernetes.io/lifecycle"               = "spot"
      }
      taints = [{
        key    = "kubernetes.io/lifecycle"
        value  = "spot"
        effect = "NO_SCHEDULE"
      }]
    }
  }
}

variable "db_config" {
  description = "Aurora PostgreSQL cluster configuration"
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
  default = {
    engine_version      = "15.4"
    instance_class      = "db.r6g.large"
    instance_count      = 2
    database_name       = "appdb"
    backup_window       = "03:00-04:00"
    maintenance_window  = "Mon:04:00-Mon:05:00"
    backup_retention    = 35
    skip_final_snapshot = false
    databases           = ["appdb", "analyticsdb"]
  }
}

variable "alarm_email" {
  description = "Email address for CloudWatch alarm notifications"
  type        = string
  default     = "platform-team@example.com"
}

variable "log_retention_days" {
  description = "CloudWatch log group retention in days"
  type        = number
  default     = 90

  validation {
    condition     = contains([1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365], var.log_retention_days)
    error_message = "log_retention_days must be a valid CloudWatch retention value."
  }
}

variable "cluster_admins" {
  description = "List of IAM ARNs granted EKS cluster admin access"
  type        = list(string)
  default     = []
}

variable "admin_role_arn" {
  description = "IAM role ARN for KMS key admin (e.g. your DevOps role)"
  type        = string
  default     = ""
}
