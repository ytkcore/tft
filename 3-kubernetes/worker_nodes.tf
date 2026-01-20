# Worker Nodes
resource "aws_instance" "worker" {
  count = var.worker_count

  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.worker_instance_type
  key_name               = aws_key_pair.rke2.key_name
  subnet_id              = data.terraform_remote_state.network.outputs.private_data_plane_subnet_ids[count.index % length(data.terraform_remote_state.network.outputs.private_data_plane_subnet_ids)]
  vpc_security_group_ids = [data.terraform_remote_state.network.outputs.worker_security_group_id]
  iam_instance_profile   = data.terraform_remote_state.network.outputs.worker_iam_instance_profile_name

  root_block_device {
    volume_type           = "gp3"
    volume_size           = var.worker_disk_size
    delete_on_termination = true
    encrypted             = true
    kms_key_id            = var.enable_cluster_encryption ? aws_kms_key.rke2[0].arn : null
  }

  user_data = base64encode(templatefile("${path.module}/templates/worker_node.sh.tpl", {
    rke2_version   = var.rke2_version
    cluster_token  = random_password.rke2_token.result
    cluster_name   = var.project_name
    server_url     = "https://${aws_lb.control_plane_nlb.dns_name}:9345"
    cis_profile    = var.cis_profile
    cloud_provider = "aws"
    region         = var.aws_region
    node_labels    = "node.kubernetes.io/instance-type=${var.worker_instance_type},topology.kubernetes.io/zone=${element(var.availability_zones, count.index % length(var.availability_zones))}"
  }))

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
    instance_metadata_tags      = "enabled"
  }

  tags = {
    Name = format("${var.project_name}-worker-%02d", count.index + 1)
    Role = "worker"
    "kubernetes.io/cluster/${var.project_name}" = "owned"
  }

  lifecycle {
    ignore_changes = [user_data]
  }

  depends_on = [
    aws_instance.control_plane_bootstrap,
    aws_instance.control_plane,
    aws_lb.control_plane_nlb
  ]
}

# CloudWatch Log Group for Workers
resource "aws_cloudwatch_log_group" "worker" {
  count             = var.enable_cloudwatch_logs ? 1 : 0
  name              = "/aws/ec2/${var.project_name}/worker"
  retention_in_days = var.log_retention_days

  tags = {
    Name = "${var.project_name}-worker-logs"
  }
}
