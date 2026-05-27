variable "project_name"        { type = string }
variable "environment"         { type = string }
variable "vpc_cidr"            { type = string }
variable "availability_zones"  { type = list(string) }
variable "private_subnets"     { type = list(string) }
variable "public_subnets"      { type = list(string) }
variable "database_subnets"    { type = list(string) }
variable "intra_subnets"       { type = list(string) }
variable "enable_nat_gateway"  { type = bool; default = true }
variable "single_nat_gateway"  { type = bool; default = false }
variable "enable_vpn_gateway"  { type = bool; default = false }
variable "aws_region"          { type = string; default = "us-east-1" }
