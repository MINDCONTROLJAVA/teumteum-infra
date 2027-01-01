terraform {
  required_version = ">= 1.7.0"

  required_providers {
    oci = {
      source  = "oracle/oci"
      version = "~> 6.15"
    }
  }

  # Cloudflare R2 (S3-compatible API) remote state backend.
  backend "s3" {
    key                         = "oci-primary/terraform.tfstate"
    region                      = "auto"
    skip_credentials_validation = true
    skip_metadata_api_check     = true
    skip_region_validation      = true
    skip_requesting_account_id  = true
    skip_s3_checksum            = true
    use_path_style              = true
  }
}

# OCI authentication is read from ~/.oci/config or OCI_* environment variables.
provider "oci" {
  region = var.oci_region
}
