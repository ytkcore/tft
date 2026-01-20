# Security Group for Bastion Host
resource "aws_security_group" "bastion" {
  name_prefix = "${var.project_name}-bastion-"
  description = "Security group for bastion host (SSM-based)"
  vpc_id      = data.terraform_remote_state.network.outputs.vpc_id

  # SSH access (optional, disabled by default)
  dynamic "ingress" {
    for_each = var.enable_ssh_access ? [1] : []
    content {
      description = "SSH from allowed CIDRs (emergency access only)"
      from_port   = 22
      to_port     = 22
      protocol    = "tcp"
      cidr_blocks = var.ssh_allowed_cidrs
    }
  }

  # HTTPS for SSM (if not using VPC endpoints)
  egress {
    description = "HTTPS for SSM and package updates"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # HTTP for package updates
  egress {
    description = "HTTP for package updates"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Allow outbound to private subnets (for accessing K8s nodes)
  egress {
    description = "Access to private subnets"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = [data.terraform_remote_state.network.outputs.vpc_cidr]
  }

  tags = {
    Name = "${var.project_name}-bastion-sg"
  }

  lifecycle {
    create_before_destroy = true
  }
}

# Security Group rules to allow bastion access to K8s nodes
resource "aws_security_group_rule" "bastion_to_control_plane" {
  type                     = "ingress"
  from_port                = 22
  to_port                  = 22
  protocol                 = "tcp"
  source_security_group_id = aws_security_group.bastion.id
  security_group_id        = data.terraform_remote_state.network.outputs.control_plane_security_group_id
  description              = "SSH from bastion"
}

resource "aws_security_group_rule" "bastion_to_worker" {
  type                     = "ingress"
  from_port                = 22
  to_port                  = 22
  protocol                 = "tcp"
  source_security_group_id = aws_security_group.bastion.id
  security_group_id        = data.terraform_remote_state.network.outputs.worker_security_group_id
  description              = "SSH from bastion"
}
