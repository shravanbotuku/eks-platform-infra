# EC2 needs this service-linked role before it can launch any spot instance in
# the account. Karpenter launches spot nodes but is not allowed to create IAM
# roles, so the role is made here, once per account, and kept between lab days.
# An account can have only one: create it here, or leave it to whoever made it.

resource "aws_iam_service_linked_role" "spot" {
  count = var.create_spot_service_linked_role ? 1 : 0

  aws_service_name = "spot.amazonaws.com"
  description      = "Lets EC2 launch and manage spot instances for Karpenter nodes"
}
