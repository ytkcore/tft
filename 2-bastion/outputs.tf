# Bastion Instance Outputs
output "bastion_instance_id" {
  description = "Bastion instance ID"
  value       = aws_instance.bastion.id
}

output "bastion_private_ip" {
  description = "Bastion private IP address"
  value       = aws_instance.bastion.private_ip
}

output "bastion_public_ip" {
  description = "Bastion public IP address (only if SSH is enabled)"
  value       = var.enable_ssh_access ? aws_eip.bastion[0].public_ip : null
}

output "bastion_security_group_id" {
  description = "Bastion security group ID"
  value       = aws_security_group.bastion.id
}

# Access Information
output "ssm_connect_command" {
  description = "AWS SSM command to connect to bastion"
  value       = "aws ssm start-session --target ${aws_instance.bastion.id} --region ${var.aws_region}"
}

output "ssh_connect_command" {
  description = "SSH command to connect to bastion (only if SSH is enabled)"
  value       = var.enable_ssh_access ? "ssh -i ${local_sensitive_file.bastion_ssh_private_key[0].filename} ec2-user@${aws_eip.bastion[0].public_ip}" : "SSH is disabled. Use SSM Session Manager."
}

output "ssh_private_key_path" {
  description = "Path to SSH private key (only if SSH is enabled)"
  value       = var.enable_ssh_access ? local_sensitive_file.bastion_ssh_private_key[0].filename : null
}

# Access Method
output "access_method" {
  description = "Bastion access method"
  value       = var.enable_ssh_access ? "SSM + SSH (Emergency)" : "SSM Only (Secure)"
}

# VPC Endpoints
output "vpc_endpoint_ssm_id" {
  description = "SSM VPC endpoint ID"
  value       = var.enable_vpc_endpoints ? aws_vpc_endpoint.ssm[0].id : null
}

output "vpc_endpoint_ec2messages_id" {
  description = "EC2 Messages VPC endpoint ID"
  value       = var.enable_vpc_endpoints ? aws_vpc_endpoint.ec2messages[0].id : null
}

output "vpc_endpoint_ssmmessages_id" {
  description = "SSM Messages VPC endpoint ID"
  value       = var.enable_vpc_endpoints ? aws_vpc_endpoint.ssmmessages[0].id : null
}

# IAM
output "bastion_iam_role_arn" {
  description = "Bastion IAM role ARN"
  value       = aws_iam_role.bastion.arn
}

output "bastion_iam_instance_profile_name" {
  description = "Bastion IAM instance profile name"
  value       = aws_iam_instance_profile.bastion.name
}
