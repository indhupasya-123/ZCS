output "alb_dns_name" {
  value = aws_lb.jupyter_alb.dns_name
}

output "ecs_service_name" {
  value = aws_ecs_service.jupyter_service.name
}

output "task_role_name" {
  value = aws_iam_role.task_role.name
}

