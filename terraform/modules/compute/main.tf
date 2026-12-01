# Fetch latest official Ubuntu 24.04 LTS (Noble Numbat) AMI
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }

  filter {
    name   = "root-device-type"
    values = ["ebs"]
  }
}

# Application Server Instance(s)
resource "aws_instance" "app_server" {
  count                       = var.app_server_count
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = var.app_instance_type
  subnet_id                   = var.subnet_id
  vpc_security_group_ids      = [var.app_security_group_id]
  key_name                    = var.key_name
  associate_public_ip_address = true

  root_block_device {
    volume_size           = 20
    volume_type           = "gp3"
    delete_on_termination = true
    encrypted             = true
  }

  lifecycle {
    ignore_changes = [ami]
  }

  tags = {
    Name        = "${var.project_name}-app-server-${count.index + 1}"
    Role        = "app_server"
    Environment = var.environment
    ManagedBy   = "Terraform"
    Project     = "DevOps-Automation"
  }
}

# Nagios Core Monitoring Server Instance
resource "aws_instance" "nagios_server" {
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = var.nagios_instance_type
  subnet_id                   = var.subnet_id
  vpc_security_group_ids      = [var.nagios_security_group_id]
  key_name                    = var.key_name
  iam_instance_profile        = var.monitoring_iam_instance_profile
  associate_public_ip_address = true

  root_block_device {
    volume_size           = 20
    volume_type           = "gp3"
    delete_on_termination = true
    encrypted             = true
  }

  lifecycle {
    ignore_changes = [ami]
  }

  tags = {
    Name        = "${var.project_name}-nagios-server"
    Role        = "nagios_server"
    Environment = var.environment
    ManagedBy   = "Terraform"
    Project     = "DevOps-Automation"
  }
}
