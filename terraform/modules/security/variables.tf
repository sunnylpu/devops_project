variable "project_name" {
  description = "Project name prefix"
  type        = string
  default     = "devops"
}

variable "environment" {
  description = "Environment name"
  type        = string
  default     = "prod"
}

variable "vpc_id" {
  description = "The VPC ID where security groups will be created"
  type        = string
}

variable "admin_ssh_cidr" {
  description = "Allowed CIDR block for administrative SSH access"
  type        = string
  default     = "0.0.0.0/0"
}
