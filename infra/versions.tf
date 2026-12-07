# Terraform + provider pins. Bump deliberately (the pyarrow-25 lesson applies to
# providers too: review the changelog, plan, then apply).
terraform {
  required_version = ">= 1.9.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # State is LOCAL by default (terraform.tfstate, gitignored) — fine for a
  # one-person, one-box deployment. For shared/remote state, create a bucket and
  # uncomment (then `terraform init -migrate-state`):
  #
  # backend "s3" {
  #   bucket       = "pno-terraform-state-<account-id>"
  #   key          = "console/terraform.tfstate"
  #   region       = "us-west-2"
  #   use_lockfile = true   # S3-native locking; no DynamoDB table needed
  # }
}
