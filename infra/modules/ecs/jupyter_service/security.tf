resource "aws_security_group" "alb_sg" {
  name        = "jupyter-alb-sg"
  description = "Security group for Jupyter ALB - allows HTTP traffic from internet"
  vpc_id      = var.vpc_id
  tags        = merge(var.tags, {
    Name = "jupyter-alb-sg"
  })

  ingress {
    description = "Allow HTTP from internet"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description = "Allow all outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_security_group" "ecs_sg" {
  name        = "jupyter-ecs-sg"
  description = "Security group for Jupyter ECS tasks - allows traffic from ALB only"
  vpc_id      = var.vpc_id
  tags        = merge(var.tags, {
    Name = "jupyter-ecs-sg"
  })

  ingress {
    description     = "Allow traffic from ALB"
    from_port       = 8888
    to_port         = 8888
    protocol        = "tcp"
    security_groups = [aws_security_group.alb_sg.id]
  }

  egress {
    description = "Allow all outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  lifecycle {
    create_before_destroy = true
  }
}