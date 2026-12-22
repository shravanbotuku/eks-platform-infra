resource "aws_vpc" "platform" {
  cidr_block = var.vpc_cidr

  # Needed for private DNS names (VPC endpoints, RDS, EKS).
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = { Name = var.name_prefix }
}

# Removes all rules from the VPC's default security group, so nothing can use it by mistake.
resource "aws_default_security_group" "vpc_default" {
  vpc_id = aws_vpc.platform.id

  tags = { Name = "${var.name_prefix}-default-do-not-use" }
}

resource "aws_internet_gateway" "internet" {
  vpc_id = aws_vpc.platform.id

  tags = { Name = "${var.name_prefix}-internet" }
}
