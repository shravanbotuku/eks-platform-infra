resource "aws_security_group" "database" {
  name        = "${local.instance_name}-database"
  description = "PostgreSQL of ${local.instance_name}, reachable from the cluster and, if allowed, the VPN"
  vpc_id      = var.vpc_id

  tags = { Name = "${local.instance_name}-database" }
}

# This lets in every pod of the cluster, because they share one security group. Which pods
# may really connect is decided by the network policies in the gitops repository.
# There is no outbound rule: a database has no reason to open connections.
resource "aws_vpc_security_group_ingress_rule" "from_cluster" {
  security_group_id            = aws_security_group.database.id
  description                  = "PostgreSQL from the cluster's nodes and pods"
  referenced_security_group_id = var.cluster_security_group_id
  ip_protocol                  = "tcp"
  from_port                    = aws_db_instance.application.port
  to_port                      = aws_db_instance.application.port
}

# Database administrators, from their own machine over the Client VPN. Being on the VPN is
# not enough: they also need IAM permission to sign in.
resource "aws_vpc_security_group_ingress_rule" "from_vpn" {
  count = var.vpn_security_group_id == null ? 0 : 1

  security_group_id            = aws_security_group.database.id
  description                  = "PostgreSQL for database administrators on the Client VPN"
  referenced_security_group_id = var.vpn_security_group_id
  ip_protocol                  = "tcp"
  from_port                    = aws_db_instance.application.port
  to_port                      = aws_db_instance.application.port
}
