resource "aws_vpc" "this" {
  cidr_block = var.vpc_cidr

  # Needed for private DNS names (VPC endpoints, RDS, EKS).
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = { Name = var.name }
}

# Removes all rules from the VPC's default security group, so nothing can use it by mistake.
resource "aws_default_security_group" "default" {
  vpc_id = aws_vpc.this.id

  tags = { Name = "${var.name}-default-do-not-use" }
}

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id

  tags = { Name = var.name }
}
