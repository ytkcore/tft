# Bastion Outputs (from bastion layer)
output "bastion_instance_id" {
  description = "Bastion instance ID (from bastion layer)"
  value       = data.terraform_remote_state.bastion.outputs.bastion_instance_id
}

output "bastion_ssm_connect_command" {
  description = "SSM command to connect to bastion"
  value       = data.terraform_remote_state.bastion.outputs.ssm_connect_command
}

output "bastion_access_method" {
  description = "Bastion access method"
  value       = data.terraform_remote_state.bastion.outputs.access_method
}

# Load Balancer Outputs
output "control_plane_nlb_dns" {
  description = "Control plane NLB DNS name"
  value       = aws_lb.control_plane_nlb.dns_name
}

output "control_plane_nlb_arn" {
  description = "Control plane NLB ARN"
  value       = aws_lb.control_plane_nlb.arn
}

output "ingress_alb_dns" {
  description = "Ingress ALB DNS name"
  value       = var.enable_alb ? aws_lb.ingress_alb[0].dns_name : null
}

output "ingress_alb_arn" {
  description = "Ingress ALB ARN"
  value       = var.enable_alb ? aws_lb.ingress_alb[0].arn : null
}

# Kubernetes API
output "kubernetes_api_endpoint" {
  description = "Kubernetes API server endpoint"
  value       = "https://${aws_lb.control_plane_nlb.dns_name}:6443"
}

# Control Plane Outputs
output "control_plane_bootstrap_private_ip" {
  description = "Bootstrap control plane node private IP"
  value       = aws_instance.control_plane_bootstrap.private_ip
}

output "control_plane_private_ips" {
  description = "Control plane nodes private IPs"
  value       = aws_instance.control_plane[*].private_ip
}

output "control_plane_instance_ids" {
  description = "Control plane instance IDs"
  value       = concat([aws_instance.control_plane_bootstrap.id], aws_instance.control_plane[*].id)
}

# Worker Outputs
output "worker_private_ips" {
  description = "Worker nodes private IPs"
  value       = aws_instance.worker[*].private_ip
}

output "worker_instance_ids" {
  description = "Worker instance IDs"
  value       = aws_instance.worker[*].id
}

# SSH and Access
output "ssh_private_key_path" {
  description = "Path to SSH private key"
  value       = local_sensitive_file.ssh_private_key.filename
}

output "rke2_token" {
  description = "RKE2 cluster join token"
  value       = random_password.rke2_token.result
  sensitive   = true
}

output "cluster_name" {
  description = "Cluster name"
  value       = var.project_name
}

# KMS
output "kms_key_id" {
  description = "KMS key ID for encryption"
  value       = var.enable_cluster_encryption ? aws_kms_key.rke2[0].id : null
}

# Helper Commands
output "ssh_control_plane_command" {
  description = "SSH command to connect to control plane (via bastion using SSM)"
  value       = "aws ssm start-session --target ${data.terraform_remote_state.bastion.outputs.bastion_instance_id} --region ${var.aws_region} --document-name AWS-StartPortForwardingSession --parameters 'portNumber=22,localPortNumber=2222' && ssh -i ${local_sensitive_file.ssh_private_key.filename} -p 2222 ubuntu@localhost"
}

output "kubeconfig_command" {
  description = "Command to retrieve kubeconfig from control plane"
  value       = "Use SSM Session Manager to access bastion first: aws ssm start-session --target ${data.terraform_remote_state.bastion.outputs.bastion_instance_id}"
}
