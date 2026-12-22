provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project     = var.project
      Environment = var.environment
      Layer       = "registry"
      ManagedBy   = "terraform"
      Repository  = "shravanbotuku/eks-platform-infra"
    }
  }
}
