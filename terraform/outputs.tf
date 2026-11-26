output "app_server_public_ip" {
  description = "Public IP address of the Application Server"
  value       = module.compute.app_server_public_ip
}

output "app_server_private_ip" {
  description = "Private IP address of the Application Server"
  value       = module.compute.app_server_private_ip
}

output "app_url" {
  description = "Public URL for the deployed Web Application"
  value       = "http://${module.compute.app_server_public_ip}"
}

output "nagios_server_public_ip" {
  description = "Public IP address of the Nagios Monitoring Server"
  value       = module.compute.nagios_server_public_ip
}

output "nagios_server_private_ip" {
  description = "Private IP address of the Nagios Monitoring Server"
  value       = module.compute.nagios_server_private_ip
}

output "nagios_url" {
  description = "Public URL for the Nagios Core Web Interface"
  value       = "http://${module.compute.nagios_server_public_ip}/nagios"
}

output "grafana_url" {
  description = "Public URL for the Grafana Real-Time Monitoring Dashboard"
  value       = "http://${module.compute.nagios_server_public_ip}:3000"
}

output "aws_health_dashboard_url" {
  description = "Direct Grafana URL for the AWS Cloud Health & Infrastructure Monitors dashboard"
  value       = "http://${module.compute.nagios_server_public_ip}:3000/d/aws-health-monitors"
}

output "prometheus_url" {
  description = "Public URL for the Prometheus Metrics Server"
  value       = "http://${module.compute.nagios_server_public_ip}:9090"
}

output "monitoring_iam_role_arn" {
  description = "ARN of the read-only IAM Role attached to the Monitoring Server for AWS Health telemetry"
  value       = aws_iam_role.monitoring_role.arn
}

output "node_exporter_metrics_url" {
  description = "Internal/Public metrics endpoint for Node Exporter on App Server"
  value       = "http://${module.compute.app_server_public_ip}:9100/metrics"
}

output "nagios_admin_user" {
  description = "Admin username for the Nagios Web Interface"
  value       = var.nagios_admin_user
}

output "nagios_admin_password" {
  description = "Admin password for the Nagios Web Interface"
  value       = var.nagios_admin_password
  sensitive   = true
}

output "ssh_command_app" {
  description = "SSH command to connect directly to the Application Server"
  value       = "ssh -i devops_key.pem ubuntu@${module.compute.app_server_public_ip}"
}

output "ssh_command_nagios" {
  description = "SSH command to connect directly to the Nagios Server"
  value       = "ssh -i devops_key.pem ubuntu@${module.compute.nagios_server_public_ip}"
}
