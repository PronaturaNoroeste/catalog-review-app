# Bootstrap: the general Pronatura IAM user (owner's decision 2026-12-09: one
# user for all Pronatura work in this personal account, not per-project). The
# console-deploy policy below is its first attachment; attach more policies to
# the same user as other Pronatura projects land. Billing note: IAM users share
# the account's single bill — per-project visibility comes from the
# project=pronatura cost-allocation tag, not from the user.
# Run ONCE with privileged credentials, then use the key it outputs as the
# `pronatura` AWS profile for everything in ../.
#
#   terraform init && terraform apply
#   terraform output -raw access_key_id
#   terraform output -raw secret_access_key   # shown once; goes in ~/.aws/credentials
#
# ⚠️ The secret key lives in this stack's terraform.tfstate (gitignored at ../.gitignore
# — state stays on this machine). Rotate the key from the IAM console at any time.
#
# Scope: everything the root module in ../ creates is named "pno-console-*"
# (var.name_prefix), so this policy is restricted to that prefix wherever the
# service supports resource-level permissions (S3, IAM, SNS, CloudFormation,
# CloudWatch). Lightsail, Route 53 and Budgets have little or no resource-level
# support, so those are service-wide — still a far cry from account admin.

terraform {
  required_version = ">= 1.9"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = "us-west-2"
}

data "aws_caller_identity" "current" {}

locals {
  account = data.aws_caller_identity.current.account_id
}

resource "aws_iam_user" "deploy" {
  name = "pronatura"
  tags = { project = "pronatura" }
}

resource "aws_iam_policy" "deploy" {
  name        = "pno-console-deploy"
  description = "Scoped deploy policy for the Pronatura console Terraform (pno-console-*)"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Sid = "Lightsail", Effect = "Allow", Action = "lightsail:*", Resource = "*" },
      { Sid = "DNSAndDomains", Effect = "Allow",
      Action = ["route53:*", "route53domains:*"], Resource = "*" },
      { Sid = "BackupBucket", Effect = "Allow", Action = "s3:*",
      Resource = ["arn:aws:s3:::pno-console-*", "arn:aws:s3:::pno-console-*/*"] },
      { Sid = "ScopedIam", Effect = "Allow",
        Action = ["iam:CreateUser", "iam:DeleteUser", "iam:GetUser", "iam:TagUser", "iam:ListUserTags",
          "iam:CreateAccessKey", "iam:DeleteAccessKey", "iam:ListAccessKeys",
          "iam:PutUserPolicy", "iam:GetUserPolicy", "iam:DeleteUserPolicy", "iam:ListUserPolicies",
          "iam:AttachUserPolicy", "iam:DetachUserPolicy", "iam:ListAttachedUserPolicies",
          "iam:CreatePolicy", "iam:DeletePolicy", "iam:GetPolicy", "iam:GetPolicyVersion",
        "iam:ListPolicyVersions", "iam:CreatePolicyVersion", "iam:DeletePolicyVersion", "iam:TagPolicy"],
        Resource = ["arn:aws:iam::${local.account}:user/pno-console-*",
      "arn:aws:iam::${local.account}:policy/pno-console-*"] },
      { Sid = "Alerts", Effect = "Allow", Action = "sns:*",
      Resource = "arn:aws:sns:*:${local.account}:pno-console-*" },
      { Sid = "AlarmStack", Effect = "Allow", Action = "cloudformation:*",
      Resource = "arn:aws:cloudformation:*:${local.account}:stack/pno-console-*/*" },
      { Sid = "HealthAlarms", Effect = "Allow", Action = "cloudwatch:*",
      Resource = "arn:aws:cloudwatch:*:${local.account}:alarm:pno-console-*" },
      { Sid = "Budgets", Effect = "Allow", Action = "budgets:*", Resource = "*" },
      { Sid = "WhoAmI", Effect = "Allow", Action = "sts:GetCallerIdentity", Resource = "*" },
    ]
  })
}

resource "aws_iam_user_policy_attachment" "deploy" {
  user       = aws_iam_user.deploy.name
  policy_arn = aws_iam_policy.deploy.arn
}

resource "aws_iam_access_key" "deploy" {
  user = aws_iam_user.deploy.name
}

output "access_key_id" {
  value     = aws_iam_access_key.deploy.id
  sensitive = true
}

output "secret_access_key" {
  value     = aws_iam_access_key.deploy.secret
  sensitive = true
}
