provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project     = var.project
      Environment = var.environment
      Layer       = "argocd"
      ManagedBy   = "terraform"
      Repository  = "shravanbotuku/eks-platform-infra"
    }
  }
}

# The cluster API is private, so this provider only works from inside the VPC
# or over the Client VPN. It logs in with a short-lived token from the AWS CLI,
# using whatever AWS profile is active (AWS_PROFILE).
provider "helm" {
  kubernetes = {
    host                   = data.aws_eks_cluster.platform.endpoint
    cluster_ca_certificate = base64decode(data.aws_eks_cluster.platform.certificate_authority[0].data)

    exec = {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args        = ["eks", "get-token", "--cluster-name", data.aws_eks_cluster.platform.name, "--region", var.region]
    }
  }
}
