output "builder_ip" {
  description = "Public IP address of the machine"
  value       = module.compute.builder_ip
}

output "ssh_command" {
  description = "Command for SSH"
  value       = "ssh -i builder-key.pem ubuntu@${module.compute.builder_ip}"
}

output "ssh_private_key_path" {
  description = "Path to the generated private SSH key"
  value       = module.compute.ssh_private_key_path
  sensitive   = true
}

output "security_group_id" {
  description = "ID of the builder security group"
  value       = module.compute.security_group_id
}