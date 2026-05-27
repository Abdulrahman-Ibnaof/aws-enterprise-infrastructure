terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.40"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.27"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 2.13"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  backend "s3" {
    bucket         = "tf-state-YOUR_ACCOUNT_ID"
    key            = "prod/infrastructure.tfstate"
    region         = "us-east-1"
    encrypt        = true
    dynamodb_table = "terraform-state-lock"
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = local.common_tags
  }
}

# Secondary region for DR
provider "aws" {
  alias  = "dr"
  region = var.dr_region

  default_tags {
    tags = merge(local.common_tags, { Region = "DR" })
  }
}

# ── Data Sources ──────────────────────────────────────────────────────────────
data "aws_caller_identity" "current" {}
data "aws_availability_zones" "available" {
  state = "available"
}

# ── VPC & Networking ──────────────────────────────────────────────────────────
module "vpc" {
  source = "./modules/vpc"

  project_name       = var.project_name
  environment        = var.environment
  vpc_cidr           = var.vpc_cidr
  availability_zones = data.aws_availability_zones.available.names
  private_subnets    = var.private_subnets
  public_subnets     = var.public_subnets
  database_subnets   = var.database_subnets
  intra_subnets      = var.intra_subnets
  enable_nat_gateway = var.enable_nat_gateway
  single_nat_gateway = var.environment != "prod"
  enable_vpn_gateway = false
}

# ── Security (KMS + IAM + Secrets Manager) ────────────────────────────────────
module "security" {
  source = "./modules/security"

  project_name   = var.project_name
  environment    = var.environment
  aws_region     = var.aws_region
  account_id     = data.aws_caller_identity.current.account_id
  vpc_id         = module.vpc.vpc_id
  admin_role_arn = var.admin_role_arn
}

# ── EKS Cluster ───────────────────────────────────────────────────────────────
module "eks" {
  source = "./modules/eks"

  project_name       = var.project_name
  environment        = var.environment
  aws_region         = var.aws_region
  vpc_id             = module.vpc.vpc_id
  private_subnet_ids = module.vpc.private_subnet_ids
  intra_subnet_ids   = module.vpc.intra_subnet_ids
  kubernetes_version = var.kubernetes_version
  kms_key_arn        = module.security.kms_key_arn
  node_groups        = var.node_groups
  cluster_admins     = var.cluster_admins
}

# ── RDS Aurora PostgreSQL ──────────────────────────────────────────────────────
module "rds" {
  source = "./modules/rds"

  project_name       = var.project_name
  environment        = var.environment
  vpc_id             = module.vpc.vpc_id
  database_subnet_ids= module.vpc.database_subnet_ids
  eks_sg_id          = module.eks.node_security_group_id
  kms_key_arn        = module.security.kms_key_arn
  db_config          = var.db_config
  secret_kms_key_arn = module.security.kms_key_arn
}

# ── Storage (S3 + ECR) ────────────────────────────────────────────────────────
module "storage" {
  source = "./modules/storage"

  project_name = var.project_name
  environment  = var.environment
  account_id   = data.aws_caller_identity.current.account_id
  kms_key_arn  = module.security.kms_key_arn
  eks_role_arn = module.eks.node_role_arn
}

# ── Monitoring (CloudWatch + Grafana) ─────────────────────────────────────────
module "monitoring" {
  source = "./modules/monitoring"

  project_name    = var.project_name
  environment     = var.environment
  aws_region      = var.aws_region
  account_id      = data.aws_caller_identity.current.account_id
  vpc_id          = module.vpc.vpc_id
  eks_cluster_name= module.eks.cluster_name
  eks_cluster_arn = module.eks.cluster_arn
  alarm_email     = var.alarm_email
  retention_days  = var.log_retention_days
}

# ── CDN (CloudFront + WAF) ────────────────────────────────────────────────────
module "cdn" {
  source = "./modules/cdn"

  project_name = var.project_name
  environment  = var.environment
  s3_bucket_id = module.storage.assets_bucket_id
  s3_bucket_arn= module.storage.assets_bucket_arn
}
