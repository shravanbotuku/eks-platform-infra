# Who may reach the internal load balancer (ArgoCD and internal applications, also ones without a
# login of their own): people on the listed Client VPNs and nothing else. Grafana has its own load
# balancer once dashboards_balancer.tf makes a group for it. Without this group the controller makes its own, open to any
# address that can reach the load balancer.
#
# The rules name the VPNs' security groups, not address ranges. VPN traffic arrives from an address
# in a private subnet, where the pods live too, so a range would let the pods in as well.
#
# It is here and not in the network root because the VPN is created after the network.

data "aws_security_group" "vpn" {
  for_each = toset(concat(var.vpn_security_group_names, var.dashboards_vpn_security_group_names))

  vpc_id = data.aws_vpc.platform.id
  name   = each.value
}

# No outbound rule: the controller adds its own second group to the load balancer, and that one
# carries the traffic to the pods.
resource "aws_security_group" "internal_balancer" {
  count = length(var.vpn_security_group_names) > 0 ? 1 : 0

  name        = "${local.name_prefix}-internal-balancer"
  description = "Internal load balancer of ${local.name_prefix}, reachable from the Client VPN only"
  vpc_id      = data.aws_vpc.platform.id

  tags = { Name = "${local.name_prefix}-internal-balancer" }
}

# Only 443. The VPN does not let port 80 out, so the redirect to HTTPS is not needed here.
resource "aws_vpc_security_group_ingress_rule" "internal_balancer_from_vpn" {
  for_each = toset(var.vpn_security_group_names)

  security_group_id            = aws_security_group.internal_balancer[0].id
  description                  = "HTTPS from people on ${each.key}"
  referenced_security_group_id = data.aws_security_group.vpn[each.key].id
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
}
