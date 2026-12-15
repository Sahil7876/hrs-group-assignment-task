# ------------------------------------------------------------------------------
# RDS PostgreSQL Multi-AZ (Primary) + Cross-Region Read Replica (eu-west-1)
# 14-Day Backup Retention + Secrets Manager Managed Credentials
# ------------------------------------------------------------------------------
resource "aws_db_subnet_group" "primary" {
  name       = "${var.project_name}-${var.environment}-db-subnet-group"
  subnet_ids = aws_subnet.database[*].id
}

resource "aws_security_group" "rds" {
  name        = "${var.project_name}-${var.environment}-rds-sg"
  description = "Allow PostgreSQL access strictly from EKS worker nodes"
  vpc_id      = aws_vpc.main.id

  ingress {
    description     = "PostgreSQL from EKS nodes only"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.eks_nodes.id]
  }

  egress {
    description = "No outbound internet needed"
    from_port   = 5432
    to_port     = 5432
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
  }
}

resource "aws_iam_role" "rds_monitoring" {
  name = "${var.project_name}-${var.environment}-rds-monitoring-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "monitoring.rds.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "rds_monitoring" {
  role       = aws_iam_role.rds_monitoring.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonRDSEnhancedMonitoringRole"
}

resource "aws_db_instance" "primary" {
  identifier     = "${var.project_name}-${var.environment}-pg"
  engine         = "postgres"
  engine_version = "16.4"
  instance_class = var.rds_instance_class

  allocated_storage     = 100
  max_allocated_storage = 500
  storage_type          = "gp3"
  storage_encrypted     = true
  kms_key_id            = aws_kms_key.platform.arn

  db_name  = "hrsplatform"
  username = "hrsadmin"
  # Credentials automatically generated & rotated in AWS Secrets Manager (no hardcoded passwords)
  manage_master_user_password   = true
  master_user_secret_kms_key_id = aws_kms_key.platform.arn

  multi_az               = true
  publicly_accessible    = false
  db_subnet_group_name   = aws_db_subnet_group.primary.name
  vpc_security_group_ids = [aws_security_group.rds.id]

  backup_retention_period               = 14 # 14-day retention per requirement
  backup_window                         = "02:00-03:00"
  maintenance_window                    = "sun:03:30-sun:04:30"
  copy_tags_to_snapshot                 = true
  deletion_protection                   = var.environment == "prod"
  skip_final_snapshot                   = var.environment != "prod"
  final_snapshot_identifier             = var.environment == "prod" ? "${var.project_name}-${var.environment}-final" : null
  auto_minor_version_upgrade            = true
  iam_database_authentication_enabled   = true
  monitoring_interval                   = 60
  monitoring_role_arn                   = aws_iam_role.rds_monitoring.arn
  enabled_cloudwatch_logs_exports       = ["postgresql", "upgrade"]
  performance_insights_enabled          = true
  performance_insights_kms_key_id       = aws_kms_key.platform.arn
  performance_insights_retention_period = 7
}

# Cross-Region DR Network & Read Replica in eu-west-1
resource "aws_vpc" "dr" {
  provider             = aws.dr
  cidr_block           = var.dr_vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags = {
    Name = "${var.project_name}-${var.environment}-dr-vpc"
  }
}

resource "aws_default_security_group" "dr_default" {
  provider = aws.dr
  vpc_id   = aws_vpc.dr.id
}

resource "aws_subnet" "dr_db" {
  provider                = aws.dr
  count                   = 2
  vpc_id                  = aws_vpc.dr.id
  cidr_block              = cidrsubnet(var.dr_vpc_cidr, 4, count.index)
  availability_zone       = count.index == 0 ? "${var.dr_region}a" : "${var.dr_region}b"
  map_public_ip_on_launch = false
}

resource "aws_db_subnet_group" "dr" {
  provider   = aws.dr
  name       = "${var.project_name}-${var.environment}-dr-db-subnet-group"
  subnet_ids = aws_subnet.dr_db[*].id
}

resource "aws_security_group" "rds_dr" {
  provider    = aws.dr
  name        = "${var.project_name}-${var.environment}-rds-dr-sg"
  description = "DR RDS PostgreSQL security group"
  vpc_id      = aws_vpc.dr.id

  ingress {
    description = "PostgreSQL within DR VPC"
    from_port   = 5432
    to_port     = 5432
    protocol    = "tcp"
    cidr_blocks = [var.dr_vpc_cidr]
  }
}

resource "aws_db_instance" "read_replica" {
  provider                              = aws.dr
  identifier                            = "${var.project_name}-${var.environment}-pg-dr-replica"
  replicate_source_db                   = aws_db_instance.primary.arn
  instance_class                        = var.rds_instance_class
  publicly_accessible                   = false
  db_subnet_group_name                  = aws_db_subnet_group.dr.name
  vpc_security_group_ids                = [aws_security_group.rds_dr.id]
  storage_encrypted                     = true
  kms_key_id                            = aws_kms_key.dr.arn
  backup_retention_period               = 14
  copy_tags_to_snapshot                 = true
  auto_minor_version_upgrade            = true
  skip_final_snapshot                   = true
  monitoring_interval                   = 60
  monitoring_role_arn                   = aws_iam_role.rds_monitoring.arn
  enabled_cloudwatch_logs_exports       = ["postgresql", "upgrade"]
  performance_insights_enabled          = true
  performance_insights_kms_key_id       = aws_kms_key.dr.arn
  performance_insights_retention_period = 7
}
