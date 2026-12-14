# One-time bootstrap: creates the S3 bucket that stores the main Terraform state.
# Uses local state on purpose (chicken-and-egg). Run once:  terraform init && terraform apply
terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.0" }
  }
}

provider "aws" {
  region = "ap-southeast-1"
  default_tags { tags = { Project = "devops-bootcamp-final", ManagedBy = "terraform" } }
}

variable "name" {
  description = "Your name, used in the bucket name"
  type        = string
  default     = "izzuddin"
}

resource "aws_s3_bucket" "state" {
  bucket = "devops-bootcamp-terraform-${var.name}"
  # Allows `terraform destroy` of the bootstrap after the project is graded
  force_destroy = true
}

resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id
  versioning_configuration { status = "Enabled" }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.state.id
  rule {
    apply_server_side_encryption_by_default { sse_algorithm = "AES256" }
  }
}

resource "aws_s3_bucket_public_access_block" "state" {
  bucket                  = aws_s3_bucket.state.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

output "state_bucket" { value = aws_s3_bucket.state.bucket }
