terraform {
  required_version = "~> 1.14"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0" # the root pins the exact version
    }
    random = {
      source  = "hashicorp/random"
      version = ">= 3.7" # first version with the ephemeral random_password
    }
  }
}
