locals {
  environment = "shared"
}

data "aws_iam_openid_connect_provider" "github" {
  url = "https://token.actions.githubusercontent.com"
}

module "gha_roles" {
  source            = "../../modules/gha-terraform-roles"
  environment       = local.environment
  github_repo       = "adambaldwin1st/fpl-ultimate-api"
  oidc_provider_arn = data.aws_iam_openid_connect_provider.github.arn
  state_bucket      = "adambaldwin-tfstate-274747834986"
  state_key         = "fpl-ultimate/shared/terraform.tfstate"
}

# ---------------------------------------------------------------------------
# One small Postgres instance shared by stage and prod (separate databases).
# Cheapest layout: default VPC, Lambdas outside any VPC, instance publicly
# reachable (Lambda has no fixed egress IP). Protection is TLS-only access and
# a generated master password held in Secrets Manager. See docs in the PR.
# ---------------------------------------------------------------------------

data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
}

resource "aws_db_subnet_group" "main" {
  name       = "fpl-ultimate"
  subnet_ids = data.aws_subnets.default.ids
}

resource "aws_security_group" "db" {
  name        = "fpl-ultimate-db"
  description = "Postgres access (TLS enforced by parameter group)"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description = "Postgres from anywhere; Lambda has no fixed IP"
    from_port   = 5432
    to_port     = 5432
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_db_parameter_group" "main" {
  name   = "fpl-ultimate-postgres16"
  family = "postgres16"

  parameter {
    name  = "rds.force_ssl"
    value = "1"
  }
}

resource "aws_db_instance" "main" {
  identifier = "fpl-ultimate"

  engine         = "postgres"
  engine_version = "16"
  instance_class = "db.t4g.micro"

  allocated_storage     = 20
  max_allocated_storage = 50
  storage_type          = "gp3"
  storage_encrypted     = true

  db_name  = "postgres"
  username = "fpl_admin"

  manage_master_user_password = true # generated and stored in Secrets Manager

  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.db.id]
  parameter_group_name   = aws_db_parameter_group.main.name
  publicly_accessible    = true

  backup_retention_period    = 7
  auto_minor_version_upgrade = true
  deletion_protection        = true
  skip_final_snapshot        = false
  final_snapshot_identifier  = "fpl-ultimate-final"
}

output "plan_role_arn" { value = module.gha_roles.plan_role_arn }
output "apply_role_arn" { value = module.gha_roles.apply_role_arn }
output "db_endpoint" { value = aws_db_instance.main.address }
output "db_master_secret_arn" { value = aws_db_instance.main.master_user_secret[0].secret_arn }
