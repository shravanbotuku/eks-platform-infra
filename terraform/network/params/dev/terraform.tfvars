# Network for dev. Applied in this project.
# Safe to commit: no account IDs or secrets.
region      = "us-east-1"
project     = "platform"
environment = "dev"

# 10.0.0.0/16, different for every environment so they can be connected later.
vpc_cidr            = "10.0.0.0/16"
azs                 = ["us-east-1a", "us-east-1b", "us-east-1c"]
public_subnets      = ["10.0.0.0/24", "10.0.1.0/24", "10.0.2.0/24"]    # load balancers, NAT
private_subnets     = ["10.0.16.0/20", "10.0.32.0/20", "10.0.48.0/20"] # nodes and pods, 4,091 IPs each
internal_lb_subnets = ["10.0.8.0/26", "10.0.8.64/26", "10.0.8.128/26"] # internal load balancer only, 59 IPs each
database_subnets    = ["10.0.4.0/24", "10.0.5.0/24", "10.0.6.0/24"]    # isolated
# 10.0.64.0/18 and up is kept free for later.

one_nat_per_az             = false # one shared NAT: cheaper, fine for the lab
enable_interface_endpoints = false
flow_log_retention_days    = 7
database_port              = 5432 # PostgreSQL

enable_waf             = true
waf_rate_limit         = 2000 # requests per IP per 5 minutes
alb_log_retention_days = 7
