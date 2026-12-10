resource "aws_ecs_service" "frontend" {
  name            = "devops-challenge-frontend"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.frontend.arn
  desired_count   = 2
  launch_type     = "FARGATE"

  lifecycle {
    # ECS releases are promoted from deploy/ecs-images.json by the GitOps job.
    ignore_changes = [desired_count, task_definition]
  }

  deployment_minimum_healthy_percent = 50
  deployment_maximum_percent         = 200
  health_check_grace_period_seconds  = 60

  network_configuration {
    subnets = [
      aws_subnet.frontend_a.id,
      aws_subnet.frontend_b.id
    ]

    security_groups  = [aws_security_group.frontend.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.frontend.arn
    container_name   = "frontend"
    container_port   = 80
  }

  depends_on = [aws_lb_listener.http]
}

resource "aws_ecs_service" "backend" {
  name            = "devops-challenge-backend"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.backend.arn
  desired_count   = 2
  launch_type     = "FARGATE"

  lifecycle {
    # ECS releases are promoted from deploy/ecs-images.json by the GitOps job.
    ignore_changes = [desired_count, task_definition]
  }

  deployment_minimum_healthy_percent = 50
  deployment_maximum_percent         = 200
  health_check_grace_period_seconds  = 60

  network_configuration {
    subnets = [
      aws_subnet.backend_a.id,
      aws_subnet.backend_b.id
    ]

    security_groups  = [aws_security_group.backend.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.backend.arn
    container_name   = "backend"
    container_port   = 8080
  }

  depends_on = [aws_lb_listener_rule.backend_api]
}
