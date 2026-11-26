terraform {
  required_version = ">= 1.5.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    tls = {
      source  = "hashicorp/tls"
      version = "~> 4.0"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.4"
    }
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = "DevOps-Automation"
      Environment = var.environment
      ManagedBy   = "Terraform"
    }
  }
}

# Module: Networking & VPC Architecture (CO4)
module "vpc" {
  source              = "./modules/vpc"
  project_name        = var.project_name
  environment         = var.environment
  vpc_cidr            = var.vpc_cidr
  public_subnet_cidrs = var.public_subnet_cidrs
  availability_zones  = var.availability_zones
}

# Module: Security Groups & Access Control (CO4)
module "security" {
  source         = "./modules/security"
  project_name   = var.project_name
  environment    = var.environment
  vpc_id         = module.vpc.vpc_id
  admin_ssh_cidr = var.admin_ssh_cidr
}

# Module: EC2 Compute Provisioning (CO4)
module "compute" {
  source                          = "./modules/compute"
  project_name                    = var.project_name
  environment                     = var.environment
  subnet_id                       = module.vpc.primary_public_subnet_id
  key_name                        = aws_key_pair.devops_key.key_name
  app_security_group_id           = module.security.app_security_group_id
  nagios_security_group_id        = module.security.nagios_security_group_id
  monitoring_iam_instance_profile = aws_iam_instance_profile.monitoring_profile.name
  app_instance_type               = var.app_instance_type
  nagios_instance_type            = var.nagios_instance_type
}
