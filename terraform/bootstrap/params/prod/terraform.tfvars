# Bootstrap for prod: its own account (template, not applied). Safe to commit: no account IDs or secrets.
region      = "us-east-1"
project     = "platform"
environment = "prod"

noncurrent_version_days = 90 # three months of old state versions for rollback

# As GitHub writes it in the token subject: owner@owner-id/repo@repo-id (the IDs are public).
github_repository               = "shravanbotuku@358654615/eks-platform-infra@1504139228"
github_repository_name          = "shravanbotuku/eks-platform-infra"
create_github_oidc_provider     = true # a separate account for this environment has none yet
create_spot_service_linked_role = true # a separate account for this environment has none yet
