# Tests for the network module. They plan against a fake AWS provider, so they
# need no AWS account. Run them with:
#   terraform init -backend=false
#   terraform test

mock_provider "aws" {
  mock_data "aws_region" {
    defaults = {
      region = "us-east-1"
    }
  }

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111111111111"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition = "aws"
    }
  }

  # Roles and policies need a valid policy document.
  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }
}

variables {
  name                       = "test"
  vpc_cidr                   = "10.0.0.0/16"
  azs                        = ["us-east-1a", "us-east-1b", "us-east-1c"]
  public_subnets             = ["10.0.0.0/24", "10.0.1.0/24", "10.0.2.0/24"]
  private_subnets            = ["10.0.16.0/20", "10.0.32.0/20", "10.0.48.0/20"]
  database_subnets           = ["10.0.4.0/24", "10.0.5.0/24", "10.0.6.0/24"]
  one_nat_per_az             = false
  enable_interface_endpoints = false
  flow_log_retention_days    = 7
  database_port              = 5432
  enable_waf                 = true
  waf_rate_limit             = 2000
  alb_log_retention_days     = 7
}

run "shared_nat_gateway" {
  command = plan

  assert {
    condition     = length(aws_subnet.public) == 3 && length(aws_subnet.private) == 3 && length(aws_subnet.database) == 3
    error_message = "There should be one subnet of each tier in each of the three zones."
  }

  assert {
    condition     = length(aws_nat_gateway.this) == 1
    error_message = "One shared NAT gateway was asked for."
  }

  assert {
    condition     = length(aws_route_table.private) == 3
    error_message = "Each zone should have its own private route table, even with one NAT gateway."
  }

  assert {
    condition     = alltrue([for s in aws_subnet.public : s.map_public_ip_on_launch == false])
    error_message = "Public subnets must not hand out public IPs automatically."
  }

  assert {
    condition     = alltrue([for s in aws_subnet.private : s.tags["karpenter.sh/discovery"] == "test"])
    error_message = "Private subnets must carry the cluster-unique Karpenter discovery tag."
  }

  assert {
    condition     = length(aws_vpc_endpoint.interface) == 0
    error_message = "No interface endpoints should exist when they are switched off."
  }

  assert {
    condition     = length(aws_default_route_table.main.route) == 0 && aws_default_route_table.main.tags["Name"] == "test-main-do-not-use"
    error_message = "The VPC's main route table must be named and hold no routes beyond the local one."
  }
}

run "one_nat_gateway_per_zone" {
  command = plan

  variables {
    one_nat_per_az             = true
    enable_interface_endpoints = true
  }

  assert {
    condition     = length(aws_nat_gateway.this) == 3
    error_message = "Three zones should get three NAT gateways."
  }

  assert {
    condition     = length(aws_vpc_endpoint.interface) == 6
    error_message = "Six interface endpoints should exist when they are switched on."
  }
}

run "database_subnets_only_accept_the_database_port" {
  command = plan

  assert {
    condition     = alltrue([for r in aws_network_acl_rule.database_in : r.from_port == 5432 && r.to_port == 5432 && r.rule_action == "allow"])
    error_message = "The database NACL may only allow the database port in."
  }
}

run "waf_can_be_switched_off" {
  command = plan

  variables {
    enable_waf = false
  }

  assert {
    condition     = length(aws_wafv2_web_acl.external) == 0
    error_message = "No web ACL should exist when the WAF is off."
  }
}

run "rejects_a_subnet_list_of_the_wrong_length" {
  command = plan

  variables {
    private_subnets = ["10.0.16.0/20", "10.0.32.0/20"]
  }

  expect_failures = [var.private_subnets]
}
