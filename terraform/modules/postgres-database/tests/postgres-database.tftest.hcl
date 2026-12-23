# Tests for the postgres-database module. They plan against fake providers, so they need no
# AWS account. Run them with:
#   terraform init -backend=false
#   terraform test

mock_provider "aws" {
  mock_data "aws_iam_policy_document" { defaults = { json = "{}" } }
  mock_data "aws_partition" { defaults = { partition = "aws" } }
  mock_data "aws_region" { defaults = { region = "us-east-1" } }
  mock_data "aws_caller_identity" { defaults = { account_id = "111111111111" } }
  mock_resource "aws_db_instance" { defaults = { resource_id = "db-TEST", port = 5432 } }
  mock_resource "aws_iam_role" { defaults = { arn = "arn:aws:iam::111111111111:role/test" } }
  mock_resource "aws_kms_key" { defaults = { arn = "arn:aws:kms:us-east-1:111111111111:key/test" } }
}

variables {
  name_prefix               = "test"
  application               = "loan-review"
  services                  = ["api", "audit"]
  cluster_name              = "test"
  secrets_path              = "platform/test"
  admin_password_version    = 1
  vpc_id                    = "vpc-0123456789abcdef0"
  subnet_group_name         = "test-database"
  cluster_security_group_id = "sg-0123456789abcdef0"
  postgres_major_version    = "18"
  instance_class            = "db.t4g.micro"
  storage_gb                = 20
  multi_az                  = false
  backup_retention_days     = 1
  log_retention_days        = 7
  protect_from_deletion     = false
}

run "the_database_is_private_and_encrypted" {
  command = plan

  assert {
    condition     = aws_db_instance.application.iam_database_authentication_enabled
    error_message = "Services sign in with IAM, so it must be on."
  }

  assert {
    condition     = aws_db_instance.application.publicly_accessible == false && aws_db_instance.application.storage_encrypted
    error_message = "The database must have no public address and an encrypted disk."
  }

  assert {
    condition     = one([for p in aws_db_parameter_group.application.parameter : p.value if p.name == "rds.force_ssl"]) == "1"
    error_message = "Connections without encryption must be refused."
  }
}

run "only_the_cluster_can_connect" {
  command = plan

  assert {
    condition     = aws_vpc_security_group_ingress_rule.from_cluster.referenced_security_group_id == "sg-0123456789abcdef0" && aws_vpc_security_group_ingress_rule.from_cluster.cidr_ipv4 == null
    error_message = "Only the cluster's security group may connect, never an address range."
  }

  assert {
    condition     = length(aws_vpc_security_group_ingress_rule.from_vpn) == 0
    error_message = "Without a VPN security group there must be no second way in."
  }
}

run "administrators_can_connect_over_the_vpn_when_allowed" {
  command = apply

  variables {
    vpn_security_group_id = "sg-0fedcba9876543210"
  }

  assert {
    condition     = one(aws_vpc_security_group_ingress_rule.from_vpn[*].referenced_security_group_id) == "sg-0fedcba9876543210" && one(aws_vpc_security_group_ingress_rule.from_vpn[*].from_port) == 5432 && one(aws_vpc_security_group_ingress_rule.from_vpn[*].to_port) == 5432
    error_message = "The VPN's security group must reach the database port and nothing else."
  }
}

# AWS checks these characters only at apply, so a plan does not catch a bad one.
run "rule_descriptions_use_characters_aws_accepts" {
  command = plan

  variables {
    vpn_security_group_id = "sg-0vpn"
  }

  assert {
    condition = alltrue([
      for rule in concat([aws_vpc_security_group_ingress_rule.from_cluster], aws_vpc_security_group_ingress_rule.from_vpn) :
      can(regex("^[a-zA-Z0-9. _:/()#,@\\[\\]+=&;{}!$*-]{1,255}$", rule.description))
    ])
    error_message = "A security group rule description has a character that AWS rejects, such as an apostrophe."
  }
}

run "each_service_signs_in_only_as_itself" {
  command = apply

  assert {
    condition     = { for service, document in data.aws_iam_policy_document.service_sign_in : service => one(document.statement[0].resources) } == { api = "arn:aws:rds-db:us-east-1:111111111111:dbuser:db-TEST/api", audit = "arn:aws:rds-db:us-east-1:111111111111:dbuser:db-TEST/audit" }
    error_message = "Each role may sign in to this database only, as its own user only."
  }

  assert {
    condition     = { for service, link in aws_eks_pod_identity_association.service : service => "${link.namespace}/${link.service_account}" } == { api = "loan-review/api", audit = "loan-review/audit" }
    error_message = "Each role must belong to the service's own service account."
  }
}

run "the_administrator_has_the_only_password" {
  command = plan

  assert {
    condition     = aws_secretsmanager_secret.admin.name == "platform/test/loan-review/database/admin"
    error_message = "The administrator login must be under the application's path."
  }
}

run "passwords_never_reach_the_state" {
  command = apply

  assert {
    condition     = aws_db_instance.application.password == null && aws_secretsmanager_secret_version.admin.secret_string_wo == null
    error_message = "Passwords must be sent as write-only values."
  }
}

run "a_protected_database_keeps_a_final_snapshot" {
  command = plan

  variables {
    protect_from_deletion = true
  }

  assert {
    condition     = aws_db_instance.application.deletion_protection && !aws_db_instance.application.skip_final_snapshot && aws_db_instance.application.final_snapshot_identifier == "test-loan-review-final"
    error_message = "A protected database must refuse deletion and keep a final snapshot."
  }
}

run "a_service_may_not_use_a_persons_name" {
  command = plan

  variables {
    services = ["api", "dba"]
  }

  expect_failures = [var.services]
}
