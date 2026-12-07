provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project   = "pronatura-console"
      ManagedBy = "terraform"
    }
  }
}

# Route 53 health checks publish their metric only to us-east-1, so the uptime
# alarm (and its SNS topic) must live there regardless of var.aws_region.
provider "aws" {
  alias  = "use1"
  region = "us-east-1"

  default_tags {
    tags = {
      Project   = "pronatura-console"
      ManagedBy = "terraform"
    }
  }
}
