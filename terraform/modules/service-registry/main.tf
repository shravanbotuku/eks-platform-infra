# One ECR repository per service, and one GitHub push role per service that can
# push only to its own repository, only from its own repository's main branch.
#
# Nodes pull with their own role (AmazonEC2ContainerRegistryPullOnly, see the
# eks-cluster and karpenter modules), so nothing here grants pull access.

locals {
  push_role_names = { for k in keys(var.services) : k => "${var.name_prefix}-ecr-push-${k}" }
}

resource "aws_ecr_repository" "service" {
  for_each = var.services

  name = each.key

  # A tag can never point at a different image later. Deploys use digests anyway;
  # this stops a tag from being reused for something else.
  image_tag_mutability = "IMMUTABLE"

  # Basic scanning on every push is free. Results show in the console and the API,
  # and CI can read them with ecr:DescribeImageScanFindings.
  image_scanning_configuration {
    scan_on_push = true
  }

  # AWS-managed ECR key: free, and it is never deleted. A customer key from the
  # network root would be deleted at every teardown and make the images unreadable.
  encryption_configuration {
    encryption_type = "KMS"
  }

  force_delete = var.force_delete
}

# One release is several entries in ECR: the tagged image index, plus one untagged image
# per CPU type (arm64, amd64). Counting everything would keep far fewer releases than
# asked for, so rule 1 counts only the release tags (git-<commit>), and rule 2 clears
# what is left. ECR never expires an image that an index still refers to, so rule 2
# cannot break a release that is kept.
resource "aws_ecr_lifecycle_policy" "service" {
  for_each = var.services

  repository = aws_ecr_repository.service[each.key].name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Keep the newest ${var.releases_to_keep} releases"
        selection = {
          tagStatus      = "tagged"
          tagPatternList = ["git-*"]
          countType      = "imageCountMoreThan"
          countNumber    = var.releases_to_keep
        }
        action = { type = "expire" }
      },
      {
        rulePriority = 2
        description  = "Remove untagged images a day after they are pushed, unless a kept release uses them"
        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = 1
        }
        action = { type = "expire" }
      },
    ]
  })
}

# Who may assume the push role: GitHub Actions, for this one repository, on main only.
data "aws_iam_policy_document" "push_trust" {
  for_each = var.services

  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [var.github_oidc_provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    # Exact match, not a wildcard: pull requests, other branches, tags and forks
    # get a different subject and cannot push.
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:${each.value.github_repository}:ref:refs/heads/main"]
    }
  }
}

resource "aws_iam_role" "push" {
  for_each = var.services

  name                 = local.push_role_names[each.key]
  assume_role_policy   = data.aws_iam_policy_document.push_trust[each.key].json
  max_session_duration = 3600
}

# What the push role may do: log in to ECR (that call has no resource), then push
# to and read from its own repository only.
data "aws_iam_policy_document" "push" {
  for_each = var.services

  statement {
    sid       = "Login"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"] # GetAuthorizationToken does not support a resource
  }

  statement {
    sid = "PushToOwnRepository"
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:InitiateLayerUpload",
      "ecr:UploadLayerPart",
      "ecr:CompleteLayerUpload",
      "ecr:PutImage",
      "ecr:BatchGetImage",             # read the manifest back (multi-arch images)
      "ecr:GetDownloadUrlForLayer",    # reuse layers already pushed
      "ecr:DescribeImages",            # find the digest of what was pushed
      "ecr:DescribeImageScanFindings", # wait for and read the scan result
    ]
    resources = [aws_ecr_repository.service[each.key].arn]
  }
}

resource "aws_iam_role_policy" "push" {
  for_each = var.services

  name   = "push-own-repository"
  role   = aws_iam_role.push[each.key].id
  policy = data.aws_iam_policy_document.push[each.key].json
}
