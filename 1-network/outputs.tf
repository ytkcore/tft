# VPC Outputs
output "vpc_id" {
  description = "VPC ID"
  value       = aws_vpc.main.id
}

output "vpc_cidr" {
  description = "VPC CIDR block"
  value       = aws_vpc.main.cidr_block
}

# Subnet Outputs
output "public_subnet_ids" {
  description = "Public subnet IDs"
  value       = aws_subnet.public[*].id
}

output "private_data_plane_subnet_ids" {
  description = "Private data plane subnet IDs"
  value       = aws_subnet.private_data_plane[*].id
}

output "private_control_plane_subnet_ids" {
  description = "Private control plane subnet IDs"
  value       = aws_subnet.private_control_plane[*].id
}

output "private_db_subnet_ids" {
  description = "Private database subnet IDs"
  value       = aws_subnet.private_db[*].id
}

# Security Group Outputs
output "bastion_security_group_id" {
  description = "Bastion security group ID"
  value       = aws_security_group.bastion.id
}

output "control_plane_security_group_id" {
  description = "Control plane security group ID"
  value       = aws_security_group.control_plane.id
}

output "worker_security_group_id" {
  description = "Worker security group ID"
  value       = aws_security_group.worker.id
}

output "alb_security_group_id" {
  description = "ALB security group ID"
  value       = aws_security_group.alb.id
}

output "nlb_security_group_id" {
  description = "NLB security group ID"
  value       = aws_security_group.nlb.id
}

output "rds_security_group_id" {
  description = "RDS security group ID"
  value       = aws_security_group.rds.id
}

# IAM Outputs
output "control_plane_iam_instance_profile_name" {
  description = "Control plane IAM instance profile name"
  value       = aws_iam_instance_profile.control_plane.name
}

output "control_plane_iam_instance_profile_arn" {
  description = "Control plane IAM instance profile ARN"
  value       = aws_iam_instance_profile.control_plane.arn
}

output "worker_iam_instance_profile_name" {
  description = "Worker IAM instance profile name"
  value       = aws_iam_instance_profile.worker.name
}

output "worker_iam_instance_profile_arn" {
  description = "Worker IAM instance profile ARN"
  value       = aws_iam_instance_profile.worker.arn
}

# NAT Gateway Outputs
output "nat_gateway_ids" {
  description = "NAT Gateway IDs"
  value       = aws_nat_gateway.main[*].id
}

output "nat_gateway_public_ips" {
  description = "NAT Gateway public IPs"
  value       = aws_eip.nat[*].public_ip
}

# Availability Zones
output "availability_zones" {
  description = "Availability zones used"
  value       = var.availability_zones
}

# Project Info
output "project_name" {
  description = "Project name"
  value       = var.project_name
}

output "environment" {
  description = "Environment name"
  value       = var.environment
}

output "random_suffix" {
  description = "Random suffix for resource names"
  value       = random_string.suffix.result
}
