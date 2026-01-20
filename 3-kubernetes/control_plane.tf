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

# First Control Plane Node (Bootstrap)
resource "aws_instance" "control_plane_bootstrap" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.control_plane_instance_type
  key_name               = aws_key_pair.rke2.key_name
  subnet_id              = data.terraform_remote_state.network.outputs.private_control_plane_subnet_ids[0]
  vpc_security_group_ids = [data.terraform_remote_state.network.outputs.control_plane_security_group_id]
  iam_instance_profile   = data.terraform_remote_state.network.outputs.control_plane_iam_instance_profile_name

  root_block_device {
    volume_type           = "gp3"
    volume_size           = var.control_plane_disk_size
    delete_on_termination = true
    encrypted             = true
    kms_key_id            = var.enable_cluster_encryption ? aws_kms_key.rke2[0].arn : null
  }

  user_data = base64encode(templatefile("${path.module}/templates/control_plane_bootstrap.sh.tpl", {
    rke2_version    = var.rke2_version
    cluster_token   = random_password.rke2_token.result
    cluster_name    = var.project_name
    cis_profile     = var.cis_profile
    pod_cidr        = "10.42.0.0/16"
    service_cidr    = "10.43.0.0/16"
    cluster_dns     = "10.43.0.10"
    cloud_provider  = "aws"
    region          = var.aws_region
    enable_encryption = var.enable_cluster_encryption
  }))

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
    instance_metadata_tags      = "enabled"
  }

  tags = {
    Name = "${var.project_name}-control-plane-01"
    Role = "control-plane"
    Type = "bootstrap"
    "kubernetes.io/cluster/${var.project_name}" = "owned"
  }

  lifecycle {
    ignore_changes = [user_data]
  }

  depends_on = [
    aws_nat_gateway.main,
    aws_iam_instance_profile.control_plane
  ]
}

# Additional Control Plane Nodes
resource "aws_instance" "control_plane" {
  count = var.control_plane_count - 1

  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.control_plane_instance_type
  key_name               = aws_key_pair.rke2.key_name
  subnet_id              = data.terraform_remote_state.network.outputs.private_control_plane_subnet_ids[count.index % length(data.terraform_remote_state.network.outputs.private_control_plane_subnet_ids)]
  vpc_security_group_ids = [data.terraform_remote_state.network.outputs.control_plane_security_group_id]
  iam_instance_profile   = data.terraform_remote_state.network.outputs.control_plane_iam_instance_profile_name

  root_block_device {
    volume_type           = "gp3"
    volume_size           = var.control_plane_disk_size
    delete_on_termination = true
    encrypted             = true
    kms_key_id            = var.enable_cluster_encryption ? aws_kms_key.rke2[0].arn : null
  }

  user_data = base64encode(templatefile("${path.module}/templates/control_plane_join.sh.tpl", {
    rke2_version      = var.rke2_version
    cluster_token     = random_password.rke2_token.result
    cluster_name      = var.project_name
    server_url        = "https://${aws_instance.control_plane_bootstrap.private_ip}:9345"
    cis_profile       = var.cis_profile
    cloud_provider    = "aws"
    region            = var.aws_region
    enable_encryption = var.enable_cluster_encryption
  }))

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
    instance_metadata_tags      = "enabled"
  }

  tags = {
    Name = format("${var.project_name}-control-plane-%02d", count.index + 2)
    Role = "control-plane"
    Type = "member"
    "kubernetes.io/cluster/${var.project_name}" = "owned"
  }

  lifecycle {
    ignore_changes = [user_data]
  }

  depends_on = [
    aws_instance.control_plane_bootstrap,
    aws_nat_gateway.main
  ]
}

# CloudWatch Log Group for Control Plane
resource "aws_cloudwatch_log_group" "control_plane" {
  count             = var.enable_cloudwatch_logs ? 1 : 0
  name              = "/aws/ec2/${var.project_name}/control-plane"
  retention_in_days = var.log_retention_days

  tags = {
    Name = "${var.project_name}-control-plane-logs"
  }
}
