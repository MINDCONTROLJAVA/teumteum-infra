terraform {
  required_version = ">= 1.7.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.70"
    }
  }

  # Cloudflare R2 (S3-compatible API) remote state backend.
  # AWS S3 is NOT used. Pass endpoint/bucket/credentials via backend.hcl
  # (`terraform init -backend-config=backend.hcl`) and environment variables
  # AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY (Cloudflare R2 API tokens).
  backend "s3" {
    key                         = "aws-dr/terraform.tfstate"
    region                      = "auto"
    skip_credentials_validation = true
    skip_metadata_api_check     = true
    skip_region_validation      = true
    skip_requesting_account_id  = true
    skip_s3_checksum            = true
    use_path_style              = true
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = var.project_name
      Environment = var.environment
      ManagedBy   = "terraform"
      Role        = "cold-dr"
    }
  }
}
