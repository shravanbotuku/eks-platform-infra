# Tests for the karpenter module. They plan against a fake AWS provider, so they
# need no AWS account. Run them with:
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
  cluster_name              = "test"
  cluster_security_group_id = "sg-0123456789abcdef0"
}

run "nodes_join_with_their_own_role_and_the_security_group_is_tagged" {
  command = plan

  assert {
    condition     = aws_eks_access_entry.node.type == "EC2_LINUX"
    error_message = "Karpenter nodes must join through an EC2_LINUX access entry."
  }

  assert {
    condition     = aws_ec2_tag.discovery.key == "karpenter.sh/discovery" && aws_ec2_tag.discovery.value == "test"
    error_message = "The cluster security group needs the cluster-unique discovery tag."
  }

  assert {
    condition     = !contains(keys(aws_iam_role_policy_attachment.node), "AmazonEKS_CNI_Policy")
    error_message = "The CNI policy belongs to the CNI's own role, not to the node role."
  }
}

run "controller_is_bound_by_pod_identity" {
  command = plan

  assert {
    condition     = aws_eks_pod_identity_association.controller.namespace == "kube-system" && aws_eks_pod_identity_association.controller.service_account == "karpenter"
    error_message = "Pod Identity must bind the controller role to the karpenter service account."
  }
}

run "interruption_events_reach_an_encrypted_queue" {
  command = plan

  assert {
    condition     = aws_sqs_queue.interruption_queue.sqs_managed_sse_enabled == true && aws_sqs_queue.interruption_queue.message_retention_seconds == 300
    error_message = "The queue must be encrypted and keep messages for five minutes."
  }

  assert {
    condition     = length(aws_cloudwatch_event_rule.interruption) == 5 && length(aws_cloudwatch_event_target.interruption) == 5
    error_message = "Every kind of interruption event needs a rule and a target."
  }
}
