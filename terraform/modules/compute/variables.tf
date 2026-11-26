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

variable "subnet_id" {
  description = "Public Subnet ID where instances are launched"
  type        = string
}

variable "key_name" {
  description = "AWS EC2 Key Pair name for SSH access"
  type        = string
}

variable "app_security_group_id" {
  description = "Security Group ID for application instances"
  type        = string
}

variable "nagios_security_group_id" {
  description = "Security Group ID for Nagios monitoring instance"
  type        = string
}

variable "app_instance_type" {
  description = "EC2 instance type for application server"
  type        = string
  default     = "t2.micro"
}

variable "nagios_instance_type" {
  description = "EC2 instance type for Nagios Core server"
  type        = string
  default     = "t3.micro"
}

variable "app_server_count" {
  description = "Number of application server instances to provision"
  type        = number
  default     = 1
}

variable "monitoring_iam_instance_profile" {
  description = "Optional IAM Instance Profile name attached to the Monitoring Server for AWS Health/CloudWatch telemetry"
  type        = string
  default     = null
}
