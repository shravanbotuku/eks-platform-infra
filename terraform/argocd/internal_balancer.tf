# Who may reach the internal load balancer (ArgoCD, Grafana, internal applications): people on the
# Client VPN and nothing else. Without this group the controller makes its own, open to any address
# that can reach the load balancer.
#
# The rule names the VPN's security group, not an address range. VPN traffic arrives from an address
# in a private subnet, where the pods live too, so a range would let the pods in as well.
#
# It is here and not in the network root because the VPN is created after the network.

data "aws_security_group" "vpn" {
  count = var.vpn_security_group_name == null ? 0 : 1

  vpc_id = data.aws_vpc.platform.id
  name   = var.vpn_security_group_name
}

# No outbound rule: the controller adds its own second group to the load balancer, and that one
# carries the traffic to the pods.
resource "aws_security_group" "internal_balancer" {
  count = var.vpn_security_group_name == null ? 0 : 1

  name        = "${local.name_prefix}-internal-balancer"
  description = "Internal load balancer of ${local.name_prefix}, reachable from the Client VPN only"
  vpc_id      = data.aws_vpc.platform.id

  tags = { Name = "${local.name_prefix}-internal-balancer" }
}

# Only 443. The VPN does not let port 80 out, so the redirect to HTTPS is not needed here.
resource "aws_vpc_security_group_ingress_rule" "internal_balancer_from_vpn" {
  count = var.vpn_security_group_name == null ? 0 : 1

  security_group_id            = aws_security_group.internal_balancer[0].id
  description                  = "HTTPS from people on the Client VPN"
  referenced_security_group_id = data.aws_security_group.vpn[0].id
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
}
