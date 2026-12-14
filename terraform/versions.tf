terraform {
  required_version = ">= 1.10"

  required_providers {
    aws    = { source = "hashicorp/aws", version = "~> 6.0" }
    tls    = { source = "hashicorp/tls", version = "~> 4.0" }
    random = { source = "hashicorp/random", version = "~> 3.6" }
  }

  # Remote state in the bucket created by ./bootstrap
  backend "s3" {
    bucket       = "devops-bootcamp-terraform-izzuddin"
    key          = "final-project/terraform.tfstate"
    region       = "ap-southeast-1"
    encrypt      = true
    use_lockfile = true # S3-native state locking (no DynamoDB needed)
  }
}

provider "aws" {
  region = var.region
  default_tags {
    tags = { Project = "devops-bootcamp-final", ManagedBy = "terraform" }
  }
}
