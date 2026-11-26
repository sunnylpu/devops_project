# ==============================================================================
# IAM Role & Instance Profile for AWS Health & CloudWatch Exporter (CO4)
# Uses short-lived STS Instance Metadata credentials instead of static AWS keys.
# ==============================================================================

resource "aws_iam_role" "monitoring_role" {
  name = "${var.project_name}-monitoring-aws-health-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
      }
    ]
  })

  tags = {
    Name        = "${var.project_name}-monitoring-aws-health-role"
    Environment = var.environment
  }
}

resource "aws_iam_role_policy" "monitoring_aws_health_policy" {
  name = "${var.project_name}-monitoring-aws-health-policy"
  role = aws_iam_role.monitoring_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "EC2AndCloudWatchReadOnlyHealth"
        Effect = "Allow"
        Action = [
          "ec2:DescribeInstances",
          "ec2:DescribeInstanceStatus",
          "ec2:DescribeVolumes",
          "cloudwatch:GetMetricData",
          "cloudwatch:GetMetricStatistics",
          "cloudwatch:ListMetrics",
          "health:DescribeEvents",
          "health:DescribeAffectedEntities"
        ]
        Resource = "*"
      },
      {
        Sid    = "TerraformRemoteStateBackendHealth"
        Effect = "Allow"
        Action = [
          "s3:ListAllMyBuckets",
          "s3:ListBucket",
          "s3:GetBucketLocation",
          "s3:GetBucketVersioning"
        ]
        Resource = "*"
      },
      {
        Sid    = "DynamoDBLockTableHealth"
        Effect = "Allow"
        Action = [
          "dynamodb:DescribeTable"
        ]
        Resource = "arn:aws:dynamodb:${var.aws_region}:*:table/devops-terraform-locks"
      }
    ]
  })
}

resource "aws_iam_instance_profile" "monitoring_profile" {
  name = "${var.project_name}-monitoring-instance-profile"
  role = aws_iam_role.monitoring_role.name
}
