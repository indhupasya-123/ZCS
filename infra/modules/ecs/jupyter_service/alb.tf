resource "aws_lb" "jupyter_alb" {
  name               = "jupyter-alb"
  internal           = false
  load_balancer_type = "application"
  subnets            = var.public_subnet_ids
  security_groups    = [aws_security_group.alb_sg.id]
  tags               = var.tags
}

resource "aws_lb_target_group" "jupyter_tg" {
  name        = "jupyter-tg"
  port        = 8888
  protocol    = "HTTP"
  target_type = "ip"
  vpc_id      = var.vpc_id
  health_check {
    path                = "/"
    port                = "8888"
    protocol            = "HTTP"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
    matcher             = "200,302"
  }
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.jupyter_alb.arn
  port              = "80"
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.jupyter_tg.arn
  }
}

