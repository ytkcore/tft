variable "aws_region" {
  description = "AWS region for resources"
  type        = string
  default     = "ap-northeast-2"
}

variable "environment" {
  description = "Environment name"
  type        = string
  default     = "production"
}

variable "project_name" {
  description = "Project name for resource naming"
  type        = string
  default     = "rke2-cluster"
}

variable "owner" {
  description = "Owner of the infrastructure"
  type        = string
  default     = "DevOps Team"
}

# Remote State Configuration
variable "state_bucket" {
  description = "S3 bucket name for terraform state"
  type        = string
}

# RKE2 Configuration
variable "rke2_version" {
  description = "RKE2 version to install"
  type        = string
  default     = "v1.29.0+rke2r1"
}

variable "kubernetes_version" {
  description = "Kubernetes version"
  type        = string
  default     = "1.29"
}

# Control Plane Configuration
variable "control_plane_instance_type" {
  description = "EC2 instance type for control plane nodes"
  type        = string
  default     = "t3.medium"
}

variable "control_plane_count" {
  description = "Number of control plane nodes (odd number recommended)"
  type        = number
  default     = 3
  
  validation {
    condition     = var.control_plane_count % 2 == 1 && var.control_plane_count >= 1
    error_message = "Control plane count must be an odd number (1, 3, 5, etc.)"
  }
}

variable "control_plane_disk_size" {
  description = "Root disk size for control plane nodes (GB)"
  type        = number
  default     = 50
}

# Worker Node Configuration
variable "worker_instance_type" {
  description = "EC2 instance type for worker nodes"
  type        = string
  default     = "t3.large"
}

variable "worker_count" {
  description = "Number of worker nodes"
  type        = number
  default     = 3
}

variable "worker_disk_size" {
  description = "Root disk size for worker nodes (GB)"
  type        = number
  default     = 100
}

# Bastion Configuration
variable "bastion_instance_type" {
  description = "EC2 instance type for bastion host"
  type        = string
  default     = "t3.micro"
}

variable "bastion_allowed_cidrs" {
  description = "CIDR blocks allowed to access bastion"
  type        = list(string)
  default     = ["0.0.0.0/0"] # Restrict this in production
}

# Load Balancer Configuration
variable "enable_alb" {
  description = "Enable Application Load Balancer"
  type        = bool
  default     = true
}

variable "enable_nlb" {
  description = "Enable Network Load Balancer for control plane"
  type        = bool
  default     = true
}

# Monitoring and Logging
variable "enable_cloudwatch_logs" {
  description = "Enable CloudWatch logs"
  type        = bool
  default     = true
}

variable "log_retention_days" {
  description = "CloudWatch log retention in days"
  type        = number
  default     = 30
}

# Security
variable "enable_cluster_encryption" {
  description = "Enable encryption for cluster secrets"
  type        = bool
  default     = true
}

variable "enable_pod_security_policy" {
  description = "Enable Pod Security Policy"
  type        = bool
  default     = true
}

variable "cis_profile" {
  description = "CIS profile level (permissive, hardened)"
  type        = string
  default     = "hardened"
  
  validation {
    condition     = contains(["permissive", "hardened"], var.cis_profile)
    error_message = "CIS profile must be either 'permissive' or 'hardened'"
  }
}

# Tags
variable "additional_tags" {
  description = "Additional tags to apply to resources"
  type        = map(string)
  default     = {}
}
