# One IAM role per service, instead of a password. EKS Pod Identity gives the role to every
# pod that runs with the service's service account, however many there are. With it a pod
# asks AWS for a token that works for 15 minutes and signs in to PostgreSQL with that.
#
# The namespace is the application's name and the service account is the service's name, as
# the gitops repository creates them. If they differ, the pod starts but cannot sign in.

data "aws_iam_policy_document" "service_trust" {
  statement {
    actions = ["sts:AssumeRole", "sts:TagSession"]

    principals {
      type        = "Service"
      identifiers = ["pods.eks.amazonaws.com"]
    }
  }
}

# Only this: sign in to this one database, as the PostgreSQL user with the service's name.
data "aws_iam_policy_document" "service_sign_in" {
  for_each = var.services

  statement {
    sid       = "SignInAsOwnUser"
    actions   = ["rds-db:connect"]
    resources = ["arn:${data.aws_partition.current.partition}:rds-db:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:dbuser:${aws_db_instance.application.resource_id}/${each.key}"]
  }
}

resource "aws_iam_role" "service" {
  for_each = var.services

  name               = "${local.instance_name}-${each.key}-database"
  description        = "Lets ${var.application} ${each.key} sign in to its database"
  assume_role_policy = data.aws_iam_policy_document.service_trust.json
}

resource "aws_iam_role_policy" "service_sign_in" {
  for_each = var.services

  name   = "database-sign-in"
  role   = aws_iam_role.service[each.key].id
  policy = data.aws_iam_policy_document.service_sign_in[each.key].json
}

resource "aws_eks_pod_identity_association" "service" {
  for_each = var.services

  cluster_name    = var.cluster_name
  namespace       = var.application
  service_account = each.key
  role_arn        = aws_iam_role.service[each.key].arn
}
