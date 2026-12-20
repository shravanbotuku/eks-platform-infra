# Bootstrap for dev: the lab account (applied). Safe to commit: no account IDs or secrets.
region      = "us-east-1"
project     = "platform"
environment = "dev"

noncurrent_version_days = 90 # three months of old state versions for rollback

# As GitHub writes it in the token subject: owner@owner-id/repo@repo-id (the IDs are public).
github_repository               = "shravanbotuku@358654615/eks-platform-infra@1504139228"
github_repository_name          = "shravanbotuku/eks-platform-infra"
create_github_oidc_provider     = false # the lab account already has one; set true in a new account
create_spot_service_linked_role = true  # the lab account has none yet; Karpenter needs it for spot nodes
