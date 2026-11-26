output "state_bucket_id" {
  description = "The S3 bucket ID/name storing remote state"
  value       = aws_s3_bucket.state_bucket.id
}

output "state_bucket_arn" {
  description = "The ARN of the S3 bucket storing remote state"
  value       = aws_s3_bucket.state_bucket.arn
}

output "dynamodb_table_name" {
  description = "The DynamoDB table name for state locking"
  value       = aws_dynamodb_table.state_locks.name
}

output "aws_region" {
  description = "The AWS region where backend resources are created"
  value       = var.aws_region
}
