resource "aws_cloudwatch_log_group" "jupyter_logs" {
  name              = "/ecs/jupyter"
  retention_in_days = 3
}

resource "aws_ecs_task_definition" "jupyter_task" {
  family                   = "jupyter-task"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = "512"
  memory                   = "1024"
  execution_role_arn       = aws_iam_role.task_execution.arn
  task_role_arn            = aws_iam_role.task_role.arn

  container_definitions = jsonencode([
    {
      name      = "jupyter"
      image     = "421777010850.dkr.ecr.us-gov-west-1.amazonaws.com/jupyter-base:latest"
      essential = true
      portMappings = [
        {
          containerPort = 8888
          hostPort      = 8888
          protocol      = "tcp"
        }
      ]
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          awslogs-group         = "/ecs/jupyter"
          awslogs-region        = var.region
          awslogs-stream-prefix = "jupyter"
        }
      }
    }
  ])
}

resource "aws_ecs_service" "jupyter_service" {
  name            = "jupyter-service"
  cluster         = var.ecs_cluster_id
  task_definition = aws_ecs_task_definition.jupyter_task.arn
  launch_type     = "FARGATE"
  desired_count   = 1
  scheduling_strategy = "REPLICA"

  network_configuration {
    subnets         = var.private_subnet_ids
    security_groups = [aws_security_group.ecs_sg.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.jupyter_tg.arn
    container_name   = "jupyter"
    container_port   = 8888
  }

  depends_on = [aws_lb_listener.http]
}

