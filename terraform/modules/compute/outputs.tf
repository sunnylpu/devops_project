output "app_server_ids" {
  description = "IDs of the application server instances"
  value       = aws_instance.app_server[*].id
}

output "app_server_public_ips" {
  description = "Public IPs of the application server instances"
  value       = aws_instance.app_server[*].public_ip
}

output "app_server_private_ips" {
  description = "Private IPs of the application server instances"
  value       = aws_instance.app_server[*].private_ip
}

output "app_server_public_ip" {
  description = "Primary application server public IP"
  value       = aws_instance.app_server[0].public_ip
}

output "app_server_private_ip" {
  description = "Primary application server private IP"
  value       = aws_instance.app_server[0].private_ip
}

output "nagios_server_id" {
  description = "ID of the Nagios server instance"
  value       = aws_instance.nagios_server.id
}

output "nagios_server_public_ip" {
  description = "Public IP of the Nagios server"
  value       = aws_instance.nagios_server.public_ip
}

output "nagios_server_private_ip" {
  description = "Private IP of the Nagios server"
  value       = aws_instance.nagios_server.private_ip
}
