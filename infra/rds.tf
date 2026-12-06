resource "aws_db_subnet_group" "main" {
  name       = "transcoder"
  subnet_ids = aws_subnet.private[*].id
}

resource "random_password" "db" {
  length  = 24
  special = false
}

# cheapest setup: smallest class, single AZ, minimum storage, no backups/monitoring
resource "aws_db_instance" "main" {
  identifier                   = "transcoder"
  engine                       = "postgres"
  instance_class               = "db.t3.micro"
  allocated_storage            = 20
  storage_type                 = "gp3"
  db_name                      = "transcoder"
  username                     = "transcoder"
  password                     = random_password.db.result
  db_subnet_group_name         = aws_db_subnet_group.main.name
  vpc_security_group_ids       = [aws_security_group.rds.id]
  publicly_accessible          = false
  multi_az                     = false
  backup_retention_period      = 0
  skip_final_snapshot          = true
  deletion_protection          = false
  performance_insights_enabled = false
  monitoring_interval          = 0
  apply_immediately            = true
}
