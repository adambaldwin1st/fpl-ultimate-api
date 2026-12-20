variable "environment" { type = string }
variable "github_repo" { type = string }
variable "oidc_provider_arn" { type = string }
variable "state_bucket" { type = string }
variable "state_key" { type = string }

locals {
  sub_prefix = "repo:${var.github_repo}"
}

data "aws_iam_policy_document" "assume_plan" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [var.oidc_provider_arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    # PR-triggered jobs (plan on pull requests) and jobs bound to this GitHub environment.
    condition {
      test     = "StringLike"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["${local.sub_prefix}:pull_request", "${local.sub_prefix}:environment:${var.environment}"]
    }
  }
}

data "aws_iam_policy_document" "assume_apply" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [var.oidc_provider_arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    # Only jobs bound to this GitHub environment (prod can require reviewer approval there).
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["${local.sub_prefix}:environment:${var.environment}"]
    }
  }
}

# Plan: read-only, plus the state lockfile for this environment.
resource "aws_iam_role" "plan" {
  name               = "fpl-ultimate-v2-${var.environment}-plan"
  assume_role_policy = data.aws_iam_policy_document.assume_plan.json
}

resource "aws_iam_role_policy_attachment" "plan_read_only" {
  role       = aws_iam_role.plan.name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

data "aws_iam_policy_document" "state" {
  statement {
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["arn:aws:s3:::${var.state_bucket}/${var.state_key}", "arn:aws:s3:::${var.state_bucket}/${var.state_key}.tflock"]
  }
  statement {
    actions   = ["s3:ListBucket"]
    resources = ["arn:aws:s3:::${var.state_bucket}"]
  }
}

resource "aws_iam_role_policy" "plan_state" {
  name   = "tfstate-lock"
  role   = aws_iam_role.plan.id
  policy = data.aws_iam_policy_document.state.json
}

# Apply: full rights, assumable only from the environment-bound apply job.
resource "aws_iam_role" "apply" {
  name               = "fpl-ultimate-v2-${var.environment}-apply"
  assume_role_policy = data.aws_iam_policy_document.assume_apply.json
}

resource "aws_iam_role_policy_attachment" "apply_admin" {
  role       = aws_iam_role.apply.name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}

output "plan_role_arn" { value = aws_iam_role.plan.arn }
output "apply_role_arn" { value = aws_iam_role.apply.arn }
