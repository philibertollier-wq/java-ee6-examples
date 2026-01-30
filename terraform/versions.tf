terraform {
  required_version = ">= 1.5.7"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.14"
    }
  }
}

provider "aws" {
  default_tags {
    tags = {
      ManagedBy = "Terraform"
      Project   = var.app_name
    }
  }
}
