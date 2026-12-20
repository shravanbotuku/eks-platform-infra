provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project     = var.project
      Environment = var.environment
      Layer       = "network"
      ManagedBy   = "terraform"
      Repository  = "shravanbotuku/eks-platform-infra"
    }
  }
}
