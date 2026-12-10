variable "jenkins_admin_cidr" {
  description = "Your public IPv4 address in CIDR notation, ending in /32"
  type        = string

  validation {
    condition     = can(cidrhost(var.jenkins_admin_cidr, 0))
    error_message = "Enter a valid IPv4 CIDR, such as 203.0.113.10/32."
  }
}

data "aws_ssm_parameter" "amazon_linux_2023" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

data "aws_caller_identity" "current" {}

resource "aws_security_group" "jenkins" {
  name        = "devops-challenge-jenkins"
  description = "Allow Jenkins web access from the administrator IP"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "devops-challenge-jenkins"
  }
}

resource "aws_vpc_security_group_ingress_rule" "jenkins_web" {
  security_group_id = aws_security_group.jenkins.id
  description       = "Jenkins web UI from administrator IP"
  cidr_ipv4         = var.jenkins_admin_cidr
  from_port         = 8080
  to_port           = 8080
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_egress_rule" "jenkins_outbound" {
  security_group_id = aws_security_group.jenkins.id
  description       = "Allow Jenkins to reach package repositories and AWS APIs"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

resource "aws_iam_role" "jenkins" {
  name = "devops-challenge-jenkins-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "ec2.amazonaws.com"
      }
      Action = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_instance_profile" "jenkins" {
  name = "devops-challenge-jenkins-profile"
  role = aws_iam_role.jenkins.name
}

resource "aws_iam_role_policy_attachment" "jenkins_ssm" {
  role       = aws_iam_role.jenkins.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_role_policy" "jenkins_deploy" {
  name = "devops-challenge-jenkins-deploy"
  role = aws_iam_role.jenkins.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "GetECRLoginToken"
        Effect   = "Allow"
        Action   = ["ecr:GetAuthorizationToken"]
        Resource = "*"
      },
      {
        Sid    = "PushToChallengeRepositories"
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:BatchGetImage",
          "ecr:CompleteLayerUpload",
          "ecr:DescribeImages",
          "ecr:InitiateLayerUpload",
          "ecr:PutImage",
          "ecr:UploadLayerPart"
        ]
        Resource = [
          aws_ecr_repository.frontend.arn,
          aws_ecr_repository.backend.arn
        ]
      },
      {
        Sid    = "DeployChallengeServices"
        Effect = "Allow"
        Action = [
          "ecs:DescribeServices",
          "ecs:UpdateService"
        ]
        Resource = [
          aws_ecs_service.frontend.arn,
          aws_ecs_service.backend.arn
        ]
      },
      {
        Sid      = "InspectTaskDefinitions"
        Effect = "Allow"
        Action = ["ecs:DescribeTaskDefinition"]
        Resource = "*"
      },
      {
        Sid      = "RegisterChallengeTaskDefinitions"
        Effect   = "Allow"
        Action   = ["ecs:RegisterTaskDefinition"]
        Resource = "arn:aws:ecs:us-east-1:${data.aws_caller_identity.current.account_id}:task-definition/devops-challenge-*"
      },
      {
        Sid      = "PassExecutionRoleToECS"
        Effect   = "Allow"
        Action   = ["iam:PassRole"]
        Resource = [aws_iam_role.ecs_task_execution.arn]
        Condition = {
          StringEquals = {
            "iam:PassedToService" = "ecs-tasks.amazonaws.com"
          }
        }
      },
      {
        Sid      = "InspectChallengeCluster"
        Effect   = "Allow"
        Action   = ["ecs:DescribeClusters"]
        Resource = [aws_ecs_cluster.main.arn]
      }
    ]
  })
}

resource "aws_instance" "jenkins" {
  ami                         = data.aws_ssm_parameter.amazon_linux_2023.value
  instance_type               = "t3.medium"
  subnet_id                   = aws_subnet.public_a.id
  vpc_security_group_ids      = [aws_security_group.jenkins.id]
  associate_public_ip_address = true
  iam_instance_profile        = aws_iam_instance_profile.jenkins.name

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  root_block_device {
    volume_size           = 50
    volume_type           = "gp3"
    encrypted             = true
    delete_on_termination = true
  }

  user_data = <<-EOF
    #!/bin/bash
    set -euxo pipefail

    dnf update -y
    dnf install -y docker java-21-amazon-corretto fontconfig git awscli-2 wget

    systemctl enable --now docker

    wget -O /etc/yum.repos.d/jenkins.repo \
      https://pkg.jenkins.io/rpm-stable/jenkins.repo
    rpm --import https://pkg.jenkins.io/rpm-stable/jenkins.io-2026.key
    dnf install -y jenkins

    usermod -aG docker jenkins

    systemctl daemon-reload
    systemctl enable --now jenkins
  EOF

  depends_on = [
    aws_iam_role_policy_attachment.jenkins_ssm,
    aws_iam_role_policy.jenkins_deploy
  ]

  tags = {
    Name = "JenkinsServer"
  }
}

resource "aws_iam_role_policy" "jenkins_cloudwatch_metrics" {
  name = "devops-challenge-jenkins-cloudwatch-metrics"
  role = aws_iam_role.jenkins.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "cloudwatch:ListMetrics",
        "cloudwatch:GetMetricData",
        "cloudwatch:GetMetricStatistics"
      ]
      Resource = "*"
    }]
  })
}

resource "aws_vpc_security_group_ingress_rule" "jenkins_grafana" {
  security_group_id = aws_security_group.jenkins.id
  description       = "Grafana UI from admin IP"
  cidr_ipv4         = var.jenkins_admin_cidr
  from_port         = 3000
  ip_protocol       = "tcp"
  to_port           = 3000
}
