# Nagios Server Security Group
resource "aws_security_group" "nagios_sg" {
  name        = "${var.project_name}-nagios-sg"
  description = "Security group for Nagios Core monitoring server"
  vpc_id      = var.vpc_id

  # Inbound SSH
  ingress {
    description = "SSH administrative access"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.admin_ssh_cidr]
  }

  # Inbound HTTP for Nagios Web UI
  ingress {
    description = "HTTP access to Nagios Web Dashboard"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Inbound Grafana Dashboard
  ingress {
    description = "Grafana Web Dashboard"
    from_port   = 3000
    to_port     = 3000
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Inbound Prometheus UI
  ingress {
    description = "Prometheus Server UI"
    from_port   = 9090
    to_port     = 9090
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # All outbound traffic allowed
  egress {
    description = "Allow all outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name        = "${var.project_name}-nagios-sg"
    Environment = var.environment
  }
}

# Application Server Security Group
resource "aws_security_group" "app_sg" {
  name        = "${var.project_name}-app-sg"
  description = "Security group for Application Server monitored by Nagios"
  vpc_id      = var.vpc_id

  # Inbound SSH
  ingress {
    description = "SSH administrative access"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.admin_ssh_cidr]
  }

  # Inbound HTTP for Web Application & health check
  ingress {
    description = "Public HTTP traffic for web application"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Inbound NRPE from Nagios Server
  ingress {
    description     = "NRPE monitoring agent check from Nagios Server"
    from_port       = 5666
    to_port         = 5666
    protocol        = "tcp"
    security_groups = [aws_security_group.nagios_sg.id]
  }

  # Inbound Prometheus Node Exporter metrics scraping
  ingress {
    description     = "Node Exporter metrics scraping from Monitoring Server and Dashboard"
    from_port       = 9100
    to_port         = 9100
    protocol        = "tcp"
    cidr_blocks     = ["0.0.0.0/0"]
  }

  # Inbound ICMP Echo (PING) from Nagios Server
  ingress {
    description     = "ICMP Ping check from Nagios Server"
    from_port       = -1
    to_port         = -1
    protocol        = "icmp"
    security_groups = [aws_security_group.nagios_sg.id]
  }

  # All outbound traffic allowed
  egress {
    description = "Allow all outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name        = "${var.project_name}-app-sg"
    Environment = var.environment
  }
}
