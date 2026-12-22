# Network for qa. Template, not applied in this project.
# Safe to commit: no account IDs or secrets.
region      = "us-east-1"
project     = "platform"
environment = "qa"

# 10.1.0.0/16, different for every environment so they can be connected later.
vpc_cidr            = "10.1.0.0/16"
azs                 = ["us-east-1a", "us-east-1b", "us-east-1c"]
public_subnets      = ["10.1.0.0/24", "10.1.1.0/24", "10.1.2.0/24"]    # load balancers, NAT
private_subnets     = ["10.1.16.0/20", "10.1.32.0/20", "10.1.48.0/20"] # nodes and pods, 4,091 IPs each
internal_lb_subnets = ["10.1.8.0/26", "10.1.8.64/26", "10.1.8.128/26"] # internal load balancer only, 59 IPs each
database_subnets    = ["10.1.4.0/24", "10.1.5.0/24", "10.1.6.0/24"]    # isolated
# 10.1.64.0/18 and up is kept free for later.

one_nat_per_az             = false # one shared NAT
enable_interface_endpoints = false
flow_log_retention_days    = 7
database_port              = 5432 # PostgreSQL

enable_waf             = true
waf_rate_limit         = 2000 # requests per IP per 5 minutes
alb_log_retention_days = 7
