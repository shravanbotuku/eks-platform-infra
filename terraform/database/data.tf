# Found by name, not from another root's state. Apply network and cluster first; without
# them the lookups fail with a clear "not found" before anything is created.
locals {
  name_prefix = "${var.project}-${var.environment}" # same name as the VPC and the cluster
}

data "aws_vpc" "platform" {
  tags = { Name = local.name_prefix }
}

data "aws_db_subnet_group" "database" {
  name = "${local.name_prefix}-database"
}

data "aws_eks_cluster" "platform" {
  name = local.name_prefix
}

# The Client VPN is a separate project. If the name is set but the VPN does not exist yet,
# the plan stops here: create the VPN first, or set the name to null.
data "aws_security_group" "vpn" {
  count = var.vpn_security_group_name == null ? 0 : 1

  vpc_id = data.aws_vpc.platform.id
  name   = var.vpn_security_group_name
}
