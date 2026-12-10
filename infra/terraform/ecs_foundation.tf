resource "aws_ecr_repository" "frontend" {
  name                 = "devops-challenge-frontend"
  image_tag_mutability = "IMMUTABLE"

  tags = {
    Name = "devops-challenge-frontend"
  }
}

resource "aws_ecr_repository" "backend" {
  name                 = "devops-challenge-backend"
  image_tag_mutability = "IMMUTABLE"

  tags = {
    Name = "devops-challenge-backend"
  }
}

resource "aws_ecs_cluster" "main" {
  name = "devops-challenge-cluster"

  tags = {
    Name = "devops-challenge-cluster"
  }
}

resource "aws_iam_role" "ecs_task_execution" {
  name = "devops-challenge-ecs-execution-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Service = "ecs-tasks.amazonaws.com"
        }
        Action = "sts:AssumeRole"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "ecs_task_execution" {
  role       = aws_iam_role.ecs_task_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_cloudwatch_log_group" "frontend" {
  name              = "/ecs/devops-challenge-frontend"
  retention_in_days = 7
}

resource "aws_cloudwatch_log_group" "backend" {
  name              = "/ecs/devops-challenge-backend"
  retention_in_days = 7
}
