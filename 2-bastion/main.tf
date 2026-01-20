terraform {
  required_version = ">= 1.5.0"
  
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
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
        Layer       = "Bastion"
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

# Data source for latest Amazon Linux 2023 AMI
data "aws_ami" "amazon_linux_2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# TLS private key for SSH access (optional)
resource "tls_private_key" "bastion_ssh" {
  count     = var.enable_ssh_access ? 1 : 0
  algorithm = "RSA"
  rsa_bits  = 4096
}

# AWS Key Pair (optional)
resource "aws_key_pair" "bastion" {
  count      = var.enable_ssh_access ? 1 : 0
  key_name   = "${var.project_name}-bastion-key"
  public_key = tls_private_key.bastion_ssh[0].public_key_openssh

  tags = {
    Name = "${var.project_name}-bastion-keypair"
  }
}

# Store private key locally (optional)
resource "local_sensitive_file" "bastion_ssh_private_key" {
  count           = var.enable_ssh_access ? 1 : 0
  content         = tls_private_key.bastion_ssh[0].private_key_pem
  filename        = "${path.module}/ssh-keys/bastion-key.pem"
  file_permission = "0600"
}
