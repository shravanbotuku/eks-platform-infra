# Who may reach the dashboards load balancer. Only Grafana is behind it, and Grafana asks for a
# sign-in. A rule on a load balancer opens everything behind it, so the developers VPN is allowed
# here and not on the internal load balancer.
#
# Without VPN names there is no group, and Grafana stays on the internal load balancer.
resource "aws_security_group" "dashboards_balancer" {
  count = length(var.dashboards_vpn_security_group_names) > 0 ? 1 : 0

  name        = "${local.name_prefix}-dashboards-balancer"
  description = "Dashboards load balancer of ${local.name_prefix}, reachable from the Client VPN only"
  vpc_id      = data.aws_vpc.platform.id

  tags = { Name = "${local.name_prefix}-dashboards-balancer" }
}

resource "aws_vpc_security_group_ingress_rule" "dashboards_balancer_from_vpn" {
  for_each = toset(var.dashboards_vpn_security_group_names)

  security_group_id            = aws_security_group.dashboards_balancer[0].id
  description                  = "HTTPS from people on ${each.key}"
  referenced_security_group_id = data.aws_security_group.vpn[each.key].id
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
}
