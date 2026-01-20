terraform {
  required_version = ">= 1.5.0"
  
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.5"
    }
    tls = {
      source  = "hashicorp/tls"
      version = "~> 4.0"
    }
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = merge(
      {
        Environment = var.environment
        Project     = var.project_name
        ManagedBy   = "Terraform"
        Owner       = var.owner
        Layer       = "Kubernetes"
      },
      var.additional_tags
    )
  }
}

# Import network layer outputs
data "terraform_remote_state" "network" {
  backend = "s3"
  
  config = {
    bucket = var.state_bucket
    key    = "network/terraform.tfstate"
    region = var.aws_region
  }
}

# Import bastion layer outputs
data "terraform_remote_state" "bastion" {
  backend = "s3"
  
  config = {
    bucket = var.state_bucket
    key    = "bastion/terraform.tfstate"
    region = var.aws_region
  }
}

# TLS private key for SSH access
resource "tls_private_key" "ssh" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

# AWS Key Pair
resource "aws_key_pair" "rke2" {
  key_name   = "${var.project_name}-rke2-${data.terraform_remote_state.network.outputs.random_suffix}"
  public_key = tls_private_key.ssh.public_key_openssh

  tags = {
    Name = "${var.project_name}-rke2-keypair"
  }
}

# Store private key locally
resource "local_sensitive_file" "ssh_private_key" {
  content         = tls_private_key.ssh.private_key_pem
  filename        = "${path.module}/ssh-keys/rke2-key.pem"
  file_permission = "0600"
}

# Generate random token for RKE2 cluster
resource "random_password" "rke2_token" {
  length  = 32
  special = false
}

# KMS Key for encryption
resource "aws_kms_key" "rke2" {
  count                   = var.enable_cluster_encryption ? 1 : 0
  description             = "KMS key for RKE2 cluster encryption"
  deletion_window_in_days = 7
  enable_key_rotation     = true

  tags = {
    Name = "${var.project_name}-rke2-kms"
  }
}

resource "aws_kms_alias" "rke2" {
  count         = var.enable_cluster_encryption ? 1 : 0
  name          = "alias/${var.project_name}-rke2"
  target_key_id = aws_kms_key.rke2[0].key_id
}

# Data source for latest Ubuntu 22.04 LTS AMI
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}
