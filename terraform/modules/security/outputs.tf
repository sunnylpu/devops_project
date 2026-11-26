output "nagios_security_group_id" {
  description = "The Security Group ID for the Nagios server"
  value       = aws_security_group.nagios_sg.id
}

output "app_security_group_id" {
  description = "The Security Group ID for the App server"
  value       = aws_security_group.app_sg.id
}
