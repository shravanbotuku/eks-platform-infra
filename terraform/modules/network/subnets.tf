# Public subnets: only load balancers and NAT gateways live here.
resource "aws_subnet" "public" {
  count = length(var.azs)

  vpc_id            = aws_vpc.platform.id
  cidr_block        = var.public_subnets[count.index]
  availability_zone = var.azs[count.index]

  # Nothing here gets a public IP automatically.
  map_public_ip_on_launch = false

  tags = {
    Name                     = "${var.name_prefix}-public-${var.azs[count.index]}"
    Tier                     = "public"
    "kubernetes.io/role/elb" = "1" # the load balancer controller puts the external ALB here
  }
}

# Private subnets: nodes and pods. Internet access only through NAT.
resource "aws_subnet" "private" {
  count = length(var.azs)

  vpc_id            = aws_vpc.platform.id
  cidr_block        = var.private_subnets[count.index]
  availability_zone = var.azs[count.index]

  tags = {
    Name                     = "${var.name_prefix}-private-${var.azs[count.index]}"
    Tier                     = "private"
    "karpenter.sh/discovery" = var.name_prefix # unique per cluster, so Karpenter finds only these
  }
}

# Internal load balancer subnets: only the internal ALB lives here, no nodes or pods.
# Pods filter traffic by source range, so the load balancer needs ranges of its own:
# allowing these lets in the load balancer and nothing else. The load balancer
# controller picks only subnets with the role tag, so with the tag here (and not
# on the private subnets) it never places the internal ALB next to the pods.
resource "aws_subnet" "internal_lb" {
  count = length(var.azs)

  vpc_id            = aws_vpc.platform.id
  cidr_block        = var.internal_lb_subnets[count.index]
  availability_zone = var.azs[count.index]

  tags = {
    Name                              = "${var.name_prefix}-internal-lb-${var.azs[count.index]}"
    Tier                              = "internal-lb"
    "kubernetes.io/role/internal-elb" = "1" # the internal ALB goes here
  }
}

# Database subnets: no route to the internet at all.
resource "aws_subnet" "database" {
  count = length(var.azs)

  vpc_id            = aws_vpc.platform.id
  cidr_block        = var.database_subnets[count.index]
  availability_zone = var.azs[count.index]

  tags = {
    Name = "${var.name_prefix}-database-${var.azs[count.index]}"
    Tier = "database"
  }
}

# Ready for RDS in the tenants layer.
resource "aws_db_subnet_group" "database" {
  name        = "${var.name_prefix}-database"
  description = "Database subnets of ${var.name_prefix}"
  subnet_ids  = aws_subnet.database[*].id

  tags = { Name = "${var.name_prefix}-database" }
}
