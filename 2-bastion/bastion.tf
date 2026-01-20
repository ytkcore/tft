# Bastion Host Instance
resource "aws_instance" "bastion" {
  ami                         = data.aws_ami.amazon_linux_2023.id
  instance_type               = var.bastion_instance_type
  key_name                    = var.enable_ssh_access ? aws_key_pair.bastion[0].key_name : null
  subnet_id                   = data.terraform_remote_state.network.outputs.public_subnet_ids[0]
  vpc_security_group_ids      = [aws_security_group.bastion.id]
  iam_instance_profile        = aws_iam_instance_profile.bastion.name
  associate_public_ip_address = true

  root_block_device {
    volume_type           = "gp3"
    volume_size           = var.bastion_disk_size
    delete_on_termination = true
    encrypted             = true
  }

  user_data = base64encode(templatefile("${path.module}/templates/bastion-userdata.sh.tpl", {
    cluster_name   = var.project_name
    aws_region     = var.aws_region
    enable_ssh     = var.enable_ssh_access
  }))

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
    instance_metadata_tags      = "enabled"
  }

  tags = {
    Name = "${var.project_name}-bastion"
    Role = "bastion"
    AccessMethod = var.enable_ssh_access ? "SSM+SSH" : "SSM-Only"
  }

  lifecycle {
    ignore_changes = [user_data, ami]
  }

  depends_on = [
    aws_vpc_endpoint.ssm,
    aws_vpc_endpoint.ec2messages,
    aws_vpc_endpoint.ssmmessages
  ]
}

# Elastic IP for Bastion (only if SSH is enabled)
resource "aws_eip" "bastion" {
  count    = var.enable_ssh_access ? 1 : 0
  domain   = "vpc"
  instance = aws_instance.bastion.id

  tags = {
    Name = "${var.project_name}-bastion-eip"
  }
}

# CloudWatch Log Group for Bastion
resource "aws_cloudwatch_log_group" "bastion" {
  count             = var.enable_cloudwatch_logs ? 1 : 0
  name              = "/aws/bastion/${var.project_name}"
  retention_in_days = var.log_retention_days

  tags = {
    Name = "${var.project_name}-bastion-logs"
  }
}
