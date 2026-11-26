variable "aws_region" {
  description = "AWS deployment region"
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Project name prefix for resource naming and tagging"
  type        = string
  default     = "devops"
}

variable "environment" {
  description = "Target deployment environment"
  type        = string
  default     = "production"
}

variable "vpc_cidr" {
  description = "CIDR block for the custom VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidrs" {
  description = "Public subnet CIDRs"
  type        = list(string)
  default     = ["10.0.1.0/24", "10.0.2.0/24"]
}

variable "availability_zones" {
  description = "Availability zones for subnet distribution"
  type        = list(string)
  default     = ["us-east-1a", "us-east-1b"]
}

variable "admin_ssh_cidr" {
  description = "CIDR block allowed to SSH into instances"
  type        = string
  default     = "0.0.0.0/0"
}

variable "app_instance_type" {
  description = "EC2 instance type for Application Server"
  type        = string
  default     = "t2.micro"
}

variable "nagios_instance_type" {
  description = "EC2 instance type for Nagios Monitoring Server"
  type        = string
  default     = "t3.micro"
}

variable "nagios_admin_user" {
  description = "Username for Nagios Web UI administrative access"
  type        = string
  default     = "nagiosadmin"
}

variable "nagios_admin_password" {
  description = "Password for Nagios Web UI administrative access"
  type        = string
  default     = "DevOpsAdmin2026!"
  sensitive   = true
}
