resource "aws_security_group" "alb" {
  name        = "devops-challenge-alb"
  description = "Allow web traffic to the Application Load Balancer"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "devops-challenge-alb"
  }
}

resource "aws_security_group" "frontend" {
  name        = "devops-challenge-frontend"
  description = "Allow frontend traffic only from the ALB"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "devops-challenge-frontend"
  }
}

resource "aws_security_group" "backend" {
  name        = "devops-challenge-backend"
  description = "Allow API traffic only from the ALB"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "devops-challenge-backend"
  }
}

resource "aws_security_group" "database" {
  name        = "devops-challenge-database"
  description = "Allow PostgreSQL traffic only from the backend"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "devops-challenge-database"
  }
}

resource "aws_vpc_security_group_ingress_rule" "alb_http" {
  security_group_id = aws_security_group.alb.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 80
  to_port           = 80
  ip_protocol       = "tcp"
  description       = "HTTP traffic from CloudFront origin"
}

resource "aws_vpc_security_group_ingress_rule" "frontend_from_alb" {
  security_group_id            = aws_security_group.frontend.id
  referenced_security_group_id = aws_security_group.alb.id
  from_port                    = 80
  to_port                      = 80
  ip_protocol                  = "tcp"
  description                  = "Web traffic from ALB"
}

resource "aws_vpc_security_group_ingress_rule" "backend_from_alb" {
  security_group_id            = aws_security_group.backend.id
  referenced_security_group_id = aws_security_group.alb.id
  from_port                    = 8080
  to_port                      = 8080
  ip_protocol                  = "tcp"
  description                  = "API traffic from ALB"
}

resource "aws_vpc_security_group_ingress_rule" "database_from_backend" {
  security_group_id            = aws_security_group.database.id
  referenced_security_group_id = aws_security_group.backend.id
  from_port                    = 5432
  to_port                      = 5432
  ip_protocol                  = "tcp"
  description                  = "PostgreSQL traffic from backend"
}

resource "aws_vpc_security_group_egress_rule" "alb_outbound" {
  security_group_id = aws_security_group.alb.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
  description       = "Allow ALB to reach its targets"
}

resource "aws_vpc_security_group_egress_rule" "frontend_outbound" {
  security_group_id = aws_security_group.frontend.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
  description       = "Allow frontend tasks to reach required services"
}

resource "aws_vpc_security_group_egress_rule" "backend_outbound" {
  security_group_id = aws_security_group.backend.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
  description       = "Allow backend tasks to reach the database and required services"
}

resource "aws_vpc_security_group_egress_rule" "database_outbound" {
  security_group_id = aws_security_group.database.id
  cidr_ipv4         = "10.0.0.0/16"
  ip_protocol       = "-1"
  description       = "Restrict database outbound traffic to the VPC"
}
