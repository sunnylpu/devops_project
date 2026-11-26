# Automated TLS RSA Private Key for SSH Access
resource "tls_private_key" "devops_ssh_key" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

# Register Public Key with AWS EC2
resource "aws_key_pair" "devops_key" {
  key_name   = "${var.project_name}-key-${var.environment}"
  public_key = tls_private_key.devops_ssh_key.public_key_openssh

  tags = {
    Name        = "${var.project_name}-key"
    Environment = var.environment
    ManagedBy   = "Terraform"
  }
}

# Save Private Key Locally with strict permissions (0600)
resource "local_sensitive_file" "private_key_pem" {
  content         = tls_private_key.devops_ssh_key.private_key_pem
  filename        = "${path.module}/devops_key.pem"
  file_permission = "0600"
}
