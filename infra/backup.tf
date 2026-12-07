# Nightly pg_dump backups land here (scripts/backup_db.sh via cron on the
# instance). Supabase free tier has NO dashboard backups — this bucket is the
# only recovery path besides the one-off local dumps.

resource "aws_s3_bucket" "backups" {
  bucket = "${var.name_prefix}-backups-${data.aws_caller_identity.current.account_id}"
}

resource "aws_s3_bucket_versioning" "backups" {
  bucket = aws_s3_bucket.backups.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_public_access_block" "backups" {
  bucket                  = aws_s3_bucket.backups.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "backups" {
  bucket = aws_s3_bucket.backups.id

  rule {
    id     = "age-out-dumps"
    status = "Enabled"

    filter {
      prefix = "pg/"
    }

    transition {
      days          = 30
      storage_class = "STANDARD_IA"
    }

    expiration {
      days = 180
    }

    noncurrent_version_expiration {
      noncurrent_days = 30
    }
  }
}

# Dedicated low-privilege principal for the cron job: write + list on this
# bucket, nothing else (deliberately NO GetObject — a leaked backup key must
# not be able to read the dumps; restores use your own admin credentials).
resource "aws_iam_user" "backup" {
  name = "${var.name_prefix}-backup"
}

resource "aws_iam_user_policy" "backup" {
  name = "put-backups-only"
  user = aws_iam_user.backup.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "UploadDumps"
        Effect   = "Allow"
        Action   = ["s3:PutObject"]
        Resource = "${aws_s3_bucket.backups.arn}/pg/*"
      },
      {
        Sid      = "ListForSanityChecks"
        Effect   = "Allow"
        Action   = ["s3:ListBucket"]
        Resource = aws_s3_bucket.backups.arn
      },
    ]
  })
}

resource "aws_iam_access_key" "backup" {
  user = aws_iam_user.backup.name
}
