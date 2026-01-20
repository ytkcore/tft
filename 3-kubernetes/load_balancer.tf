# Network Load Balancer for Control Plane API
resource "aws_lb" "control_plane_nlb" {
  name               = "${var.project_name}-cp-nlb"
  internal           = false
  load_balancer_type = "network"
  subnets            = data.terraform_remote_state.network.outputs.public_subnet_ids

  enable_deletion_protection = false
  enable_cross_zone_load_balancing = true

  tags = {
    Name = "${var.project_name}-control-plane-nlb"
  }
}

# Target Group for Kubernetes API (6443)
resource "aws_lb_target_group" "k8s_api" {
  name     = "${var.project_name}-k8s-api-tg"
  port     = 6443
  protocol = "TCP"
  vpc_id   = data.terraform_remote_state.network.outputs.vpc_id

  health_check {
    enabled             = true
    interval            = 10
    port                = 6443
    protocol            = "TCP"
    healthy_threshold   = 2
    unhealthy_threshold = 2
  }

  deregistration_delay = 30

  tags = {
    Name = "${var.project_name}-k8s-api-tg"
  }
}

# Target Group for RKE2 Supervisor (9345)
resource "aws_lb_target_group" "rke2_supervisor" {
  name     = "${var.project_name}-rke2-sup-tg"
  port     = 9345
  protocol = "TCP"
  vpc_id   = data.terraform_remote_state.network.outputs.vpc_id

  health_check {
    enabled             = true
    interval            = 10
    port                = 9345
    protocol            = "TCP"
    healthy_threshold   = 2
    unhealthy_threshold = 2
  }

  deregistration_delay = 30

  tags = {
    Name = "${var.project_name}-rke2-supervisor-tg"
  }
}

# NLB Listener for Kubernetes API
resource "aws_lb_listener" "k8s_api" {
  load_balancer_arn = aws_lb.control_plane_nlb.arn
  port              = 6443
  protocol          = "TCP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.k8s_api.arn
  }
}

# NLB Listener for RKE2 Supervisor
resource "aws_lb_listener" "rke2_supervisor" {
  load_balancer_arn = aws_lb.control_plane_nlb.arn
  port              = 9345
  protocol          = "TCP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.rke2_supervisor.arn
  }
}

# Attach bootstrap control plane to target groups
resource "aws_lb_target_group_attachment" "k8s_api_bootstrap" {
  target_group_arn = aws_lb_target_group.k8s_api.arn
  target_id        = aws_instance.control_plane_bootstrap.id
  port             = 6443
}

resource "aws_lb_target_group_attachment" "rke2_supervisor_bootstrap" {
  target_group_arn = aws_lb_target_group.rke2_supervisor.arn
  target_id        = aws_instance.control_plane_bootstrap.id
  port             = 9345
}

# Attach additional control planes to target groups
resource "aws_lb_target_group_attachment" "k8s_api" {
  count            = var.control_plane_count - 1
  target_group_arn = aws_lb_target_group.k8s_api.arn
  target_id        = aws_instance.control_plane[count.index].id
  port             = 6443
}

resource "aws_lb_target_group_attachment" "rke2_supervisor" {
  count            = var.control_plane_count - 1
  target_group_arn = aws_lb_target_group.rke2_supervisor.arn
  target_id        = aws_instance.control_plane[count.index].id
  port             = 9345
}

# Application Load Balancer for Ingress
resource "aws_lb" "ingress_alb" {
  count              = var.enable_alb ? 1 : 0
  name               = "${var.project_name}-ingress-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [data.terraform_remote_state.network.outputs.alb_security_group_id]
  subnets            = data.terraform_remote_state.network.outputs.public_subnet_ids

  enable_deletion_protection = false
  enable_http2              = true

  tags = {
    Name = "${var.project_name}-ingress-alb"
  }
}

# Target Group for HTTP ingress
resource "aws_lb_target_group" "http_ingress" {
  count    = var.enable_alb ? 1 : 0
  name     = "${var.project_name}-http-ingress-tg"
  port     = 80
  protocol = "HTTP"
  vpc_id   = data.terraform_remote_state.network.outputs.vpc_id

  health_check {
    enabled             = true
    interval            = 30
    path                = "/healthz"
    port                = "traffic-port"
    protocol            = "HTTP"
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 2
    matcher             = "200-399"
  }

  deregistration_delay = 30

  stickiness {
    enabled = true
    type    = "lb_cookie"
  }

  tags = {
    Name = "${var.project_name}-http-ingress-tg"
  }
}

# Target Group for HTTPS ingress
resource "aws_lb_target_group" "https_ingress" {
  count    = var.enable_alb ? 1 : 0
  name     = "${var.project_name}-https-ingress-tg"
  port     = 443
  protocol = "HTTPS"
  vpc_id   = data.terraform_remote_state.network.outputs.vpc_id

  health_check {
    enabled             = true
    interval            = 30
    path                = "/healthz"
    port                = "traffic-port"
    protocol            = "HTTPS"
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 2
    matcher             = "200-399"
  }

  deregistration_delay = 30

  stickiness {
    enabled = true
    type    = "lb_cookie"
  }

  tags = {
    Name = "${var.project_name}-https-ingress-tg"
  }
}

# ALB Listener for HTTP
resource "aws_lb_listener" "http" {
  count             = var.enable_alb ? 1 : 0
  load_balancer_arn = aws_lb.ingress_alb[0].arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = "redirect"
    redirect {
      port        = "443"
      protocol    = "HTTPS"
      status_code = "HTTP_301"
    }
  }
}

# ALB Listener for HTTPS (requires ACM certificate)
resource "aws_lb_listener" "https" {
  count             = var.enable_alb ? 1 : 0
  load_balancer_arn = aws_lb.ingress_alb[0].arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS-1-2-2017-01"
  # certificate_arn   = aws_acm_certificate.main.arn # Add your certificate

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.https_ingress[0].arn
  }
}

# Attach workers to HTTP target group
resource "aws_lb_target_group_attachment" "http_ingress" {
  count            = var.enable_alb ? var.worker_count : 0
  target_group_arn = aws_lb_target_group.http_ingress[0].arn
  target_id        = aws_instance.worker[count.index].id
  port             = 80
}

# Attach workers to HTTPS target group
resource "aws_lb_target_group_attachment" "https_ingress" {
  count            = var.enable_alb ? var.worker_count : 0
  target_group_arn = aws_lb_target_group.https_ingress[0].arn
  target_id        = aws_instance.worker[count.index].id
  port             = 443
}
