output "builder_ip" {
  description = "Public IP address of the EC2 instance"
  value       = aws_instance.builder.public_ip
}

output "ssh_private_key_path" {
  description = "Path to the generated private SSH key"
  value       = local_file.ssh_key_file.filename
}

output "security_group_id" {
  description = "ID of the builder security group"
  value       = aws_security_group.builder_sg.id
}
