variable "aws_region" {
  description = "AWS region for the remote state backend resources"
  type        = string
  default     = "us-east-1"
}

variable "state_bucket_prefix" {
  description = "Prefix for the S3 bucket storing Terraform remote state"
  type        = string
  default     = "devops-tfstate"
}

variable "dynamodb_table_name" {
  description = "DynamoDB table name used for Terraform state locking"
  type        = string
  default     = "devops-terraform-locks"
}

variable "environment" {
  description = "Environment name tag"
  type        = string
  default     = "production"
}
