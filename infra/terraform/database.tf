resource "aws_db_subnet_group" "main" {
  name       = "devops-challenge-db-subnets"
  subnet_ids = [aws_subnet.database_a.id, aws_subnet.database_b.id]

  tags = {
    Name = "devops-challenge-db-subnets"
  }
}

resource "aws_db_instance" "main" {
  identifier        = "devops-challenge-postgres"
  engine            = "postgres"
  instance_class    = "db.t3.micro"
  allocated_storage = 20
  storage_type      = "gp3"
  db_name           = "challenge_db"
  username          = "challenge_admin"

  manage_master_user_password = true

  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.database.id]

  publicly_accessible = false
  multi_az            = true
  storage_encrypted   = true

  backup_retention_period = 1
  deletion_protection     = false
  skip_final_snapshot     = true

  tags = {
    Name = "devops-challenge-postgres"
  }
}
