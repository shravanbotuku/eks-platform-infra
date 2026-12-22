# Tests for the eks-cluster module. They plan against a fake AWS provider, so
# they need no AWS account. Run them with:
#   terraform init -backend=false
#   terraform test

mock_provider "aws" {
  mock_data "aws_region" {
    defaults = {
      region = "us-east-1"
    }
  }

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111111111111"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition = "aws"
    }
  }

  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }
}

variables {
  cluster_name       = "test"
  kubernetes_version = "1.36"
  subnet_ids         = ["subnet-a", "subnet-b", "subnet-c"]
  admin_role_arns    = ["arn:aws:iam::111111111111:role/admin"]
  log_types          = ["api", "audit", "authenticator"]
  log_retention_days = 7

  addon_versions = {
    vpc_cni                = "v1.0.0-eksbuild.1"
    kube_proxy             = "v1.0.0-eksbuild.1"
    eks_pod_identity_agent = "v1.0.0-eksbuild.1"
    coredns                = "v1.0.0-eksbuild.1"
    aws_ebs_csi_driver     = "v1.0.0-eksbuild.1"
    metrics_server         = "v1.0.0-eksbuild.1"
  }

  node_instance_types  = ["t4g.medium"]
  node_ami_type        = "AL2023_ARM_64_STANDARD"
  node_release_version = "1.36.0-20260101"
  node_desired_size    = 2
  node_min_size        = 2
  node_max_size        = 3
  node_disk_size       = 20
}

run "api_is_private_only" {
  command = plan

  assert {
    condition     = aws_eks_cluster.platform.vpc_config[0].endpoint_public_access == false && aws_eks_cluster.platform.vpc_config[0].endpoint_private_access == true
    error_message = "The API endpoint must be private only."
  }
}

run "access_is_through_access_entries_only" {
  command = plan

  assert {
    condition     = aws_eks_cluster.platform.access_config[0].authentication_mode == "API"
    error_message = "Authentication must use access entries only, no aws-auth ConfigMap."
  }

  assert {
    condition     = aws_eks_cluster.platform.access_config[0].bootstrap_cluster_creator_admin_permissions == false
    error_message = "The role that creates the cluster must not get admin automatically."
  }

  assert {
    condition     = length(aws_eks_access_policy_association.admin) == 1
    error_message = "Each admin role should get one cluster-admin policy association."
  }
}

run "secrets_are_encrypted_and_support_stays_standard" {
  command = plan

  assert {
    condition     = contains(aws_eks_cluster.platform.encryption_config[0].resources, "secrets")
    error_message = "Kubernetes Secrets must be encrypted with the cluster KMS key."
  }

  assert {
    condition     = aws_eks_cluster.platform.upgrade_policy[0].support_type == "STANDARD"
    error_message = "The cluster must not move to paid extended support."
  }

  assert {
    condition     = aws_kms_key.cluster.enable_key_rotation == true
    error_message = "The cluster key must rotate."
  }
}

run "system_nodes_are_tainted_and_cannot_reach_node_credentials" {
  command = plan

  assert {
    condition     = aws_launch_template.system.metadata_options[0].http_tokens == "required" && aws_launch_template.system.metadata_options[0].http_put_response_hop_limit == 1
    error_message = "Nodes must require IMDSv2 with a hop limit of 1."
  }

  assert {
    condition     = aws_launch_template.system.block_device_mappings[0].ebs[0].encrypted == "true"
    error_message = "Node root volumes must be encrypted."
  }

  assert {
    condition     = one(aws_eks_node_group.system.taint).key == "CriticalAddonsOnly" && one(aws_eks_node_group.system.taint).effect == "NO_SCHEDULE"
    error_message = "System nodes must carry the CriticalAddonsOnly taint."
  }

  assert {
    condition     = aws_eks_node_group.system.scaling_config[0].desired_size == 2
    error_message = "The system node group should start with the asked-for size."
  }
}

run "rejects_a_malformed_version" {
  command = plan

  variables {
    kubernetes_version = "v1.36"
  }

  expect_failures = [var.kubernetes_version]
}
