locals {
  nat_count = var.one_nat_per_az ? length(var.azs) : 1
}

# The VPC's main route table. AWS creates it with the VPC, and any subnet without
# its own association would fall back to it. Taking it into Terraform names it
# and keeps it at the local route only (route = [] removes anything added by
# hand), so a subnet that falls back to it gets no internet path. Every subnet
# here has its own table, so nothing uses it.
resource "aws_default_route_table" "vpc_main" {
  default_route_table_id = aws_vpc.platform.default_route_table_id

  route = []

  tags = { Name = "${var.name_prefix}-main-do-not-use" }
}

# NAT gateways: let private subnets reach the internet (to download images and
# packages) without being reachable from it.
resource "aws_eip" "nat" {
  count = local.nat_count

  domain = "vpc"

  tags = { Name = "${var.name_prefix}-nat-${var.azs[count.index]}" }

  depends_on = [aws_internet_gateway.internet]
}

resource "aws_nat_gateway" "private_egress" {
  count = local.nat_count

  allocation_id = aws_eip.nat[count.index].id
  subnet_id     = aws_subnet.public[count.index].id

  tags = { Name = "${var.name_prefix}-nat-${var.azs[count.index]}" }

  depends_on = [aws_internet_gateway.internet]
}

# Public route table, shared by all zones: internet traffic goes to the internet gateway.
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.platform.id

  tags = { Name = "${var.name_prefix}-public" }
}

resource "aws_route" "public_internet" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.internet.id
}

resource "aws_route_table_association" "public" {
  count = length(var.azs)

  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

# Private route tables, one per zone: internet traffic goes to a NAT gateway.
# With one shared NAT gateway, every table points to it.
resource "aws_route_table" "private" {
  count = length(var.azs)

  vpc_id = aws_vpc.platform.id

  tags = { Name = "${var.name_prefix}-private-${var.azs[count.index]}" }
}

resource "aws_route" "private_nat" {
  count = length(var.azs)

  route_table_id         = aws_route_table.private[count.index].id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.private_egress[var.one_nat_per_az ? count.index : 0].id
}

resource "aws_route_table_association" "private" {
  count = length(var.azs)

  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private[count.index].id
}

# Internal load balancer route table: only the local route. The internal ALB
# answers clients inside the VPC and over the VPN and needs no internet path;
# access logs are written by the load balancer service, not through this subnet.
resource "aws_route_table" "internal_lb" {
  vpc_id = aws_vpc.platform.id

  tags = { Name = "${var.name_prefix}-internal-lb" }
}

resource "aws_route_table_association" "internal_lb" {
  count = length(var.azs)

  subnet_id      = aws_subnet.internal_lb[count.index].id
  route_table_id = aws_route_table.internal_lb.id
}

# Database route table: only the local route that every VPC route table has.
resource "aws_route_table" "database" {
  vpc_id = aws_vpc.platform.id

  tags = { Name = "${var.name_prefix}-database" }
}

resource "aws_route_table_association" "database" {
  count = length(var.azs)

  subnet_id      = aws_subnet.database[count.index].id
  route_table_id = aws_route_table.database.id
}
