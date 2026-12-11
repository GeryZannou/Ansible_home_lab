# INSECURE version of the log bucket — for the Checkov before/after exercise only.
# Do NOT use this as a template for real infrastructure. Every protection the
# secure bucket has was deliberately removed here:
#   - no public access block (this bucket can be made public)
#   - no encryption (objects stored unencrypted)
#   - no versioning (overwrites and deletes are permanent)
#   - no lifecycle (logs never expire)
#   - the reader role can do s3:* on * (no least privilege)
#
# Place as: cloud/terraform/insecure_bucket/main.tf
#
# Scan both folders and compare:
#   ~/venvs/checkov/bin/checkov -d cloud/terraform/secure_bucket --compact --quiet
#   ~/venvs/checkov/bin/checkov -d cloud/terraform/insecure_bucket --compact --quiet

terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region                      = "us-east-1"
  access_key                  = "test"
  secret_key                  = "test"
  skip_credentials_validation = true
  skip_requesting_account_id  = true
  skip_metadata_api_check     = true
  s3_use_path_style           = true

  endpoints {
    s3  = "http://192.168.56.5:4566"
    iam = "http://192.168.56.5:4566"
    sts = "http://192.168.56.5:4566"
  }
}

resource "aws_s3_bucket" "logs" {
  bucket = "lab-insecure-logs"
  # REMOVED: public access block — this bucket can be made public.
  # REMOVED: versioning — overwrites and deletes are permanent.
  # REMOVED: server-side encryption — objects are stored unencrypted.
  # REMOVED: lifecycle — logs never expire.
}

# No least privilege: this role can do anything to any bucket.
resource "aws_iam_role" "log_reader" {
  name = "log-reader-insecure"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy" "log_reader" {
  name = "log-reader-wide-open"
  role = aws_iam_role.log_reader.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["s3:*"]
      Resource = ["*"]
    }]
  })
}
