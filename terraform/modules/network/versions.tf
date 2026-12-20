terraform {
  required_version = "~> 1.14"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.28" # lowest version the VPC module supports; the root pins the exact one
    }
  }
}
