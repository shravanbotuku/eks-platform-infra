# Network for prod. Template, not applied in this project.
# Safe to commit: no account IDs or secrets.
region      = "us-east-1"
project     = "platform"
environment = "prod"

# 10.2.0.0/16, different for every environment so they can be connected later.
vpc_cidr            = "10.2.0.0/16"
azs                 = ["us-east-1a", "us-east-1b", "us-east-1c"]
public_subnets      = ["10.2.0.0/24", "10.2.1.0/24", "10.2.2.0/24"]    # load balancers, NAT
private_subnets     = ["10.2.16.0/20", "10.2.32.0/20", "10.2.48.0/20"] # nodes and pods, 4,091 IPs each
internal_lb_subnets = ["10.2.8.0/26", "10.2.8.64/26", "10.2.8.128/26"] # internal load balancer only, 59 IPs each
database_subnets    = ["10.2.4.0/24", "10.2.5.0/24", "10.2.6.0/24"]    # isolated
# 10.2.64.0/18 and up is kept free for later.

one_nat_per_az             = true # one per zone: a zone failure does not cut egress
enable_interface_endpoints = true
flow_log_retention_days    = 90
database_port              = 5432 # PostgreSQL

enable_waf             = true
waf_rate_limit         = 2000 # requests per IP per 5 minutes
alb_log_retention_days = 90
