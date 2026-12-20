locals {
  environment = "stage"
  api_domain  = "stage.api.fplultimate.com"
}

# Shared, account-wide resources owned by the legacy terraform/ root. Looked up, never managed here.
data "aws_route53_zone" "primary" {
  name         = "fplultimate.com."
  private_zone = false
}

data "aws_iam_openid_connect_provider" "github" {
  url = "https://token.actions.githubusercontent.com"
}

data "aws_caller_identity" "current" {}

module "gha_roles" {
  source            = "../../modules/gha-terraform-roles"
  environment       = local.environment
  github_repo       = "adambaldwin1st/fpl-ultimate-api"
  oidc_provider_arn = data.aws_iam_openid_connect_provider.github.arn
  state_bucket      = "adambaldwin-tfstate-274747834986"
  state_key         = "fpl-ultimate/stage/terraform.tfstate"
}

output "plan_role_arn" { value = module.gha_roles.plan_role_arn }
output "apply_role_arn" { value = module.gha_roles.apply_role_arn }
