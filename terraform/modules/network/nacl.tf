# Network ACL on the database subnets. Security groups already filter by instance;
# this is a second wall at the subnet edge. It allows only the database port
# from the private subnets, and the replies back to them. Everything else is denied.
resource "aws_network_acl" "database" {
  vpc_id     = aws_vpc.platform.id
  subnet_ids = aws_subnet.database[*].id

  tags = { Name = "${var.name_prefix}-database" }
}

resource "aws_network_acl_rule" "database_in" {
  count = length(var.private_subnets)

  network_acl_id = aws_network_acl.database.id
  rule_number    = 100 + count.index
  egress         = false
  protocol       = "tcp"
  rule_action    = "allow"
  cidr_block     = var.private_subnets[count.index]
  from_port      = var.database_port
  to_port        = var.database_port
}

resource "aws_network_acl_rule" "database_out" {
  count = length(var.private_subnets)

  network_acl_id = aws_network_acl.database.id
  rule_number    = 100 + count.index
  egress         = true
  protocol       = "tcp"
  rule_action    = "allow"
  cidr_block     = var.private_subnets[count.index]
  from_port      = 1024 # replies go to the client's temporary port
  to_port        = 65535
}
