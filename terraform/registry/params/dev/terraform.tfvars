# Image registry for the six services. Account-wide: owned by dev in this lab.
# Safe to commit: no account IDs or secrets. The owner and repository IDs below are
# public; GitHub puts them in the OIDC token subject (immutable subject format).
region      = "us-east-1"
project     = "platform"
environment = "dev"

services = {
  "loan-portal-web"              = { github_repository = "shravanbotuku@358654615/loan-portal-web@1505652415" }
  "loan-portal-applications-api" = { github_repository = "shravanbotuku@358654615/loan-portal-applications-api@1505652849" }
  "loan-portal-status-api"       = { github_repository = "shravanbotuku@358654615/loan-portal-status-api@1505653206" }
  "loan-review-api"              = { github_repository = "shravanbotuku@358654615/loan-review-api@1505653625" }
  "loan-review-decision-engine"  = { github_repository = "shravanbotuku@358654615/loan-review-decision-engine@1505654017" }
  "loan-review-audit"            = { github_repository = "shravanbotuku@358654615/loan-review-audit@1505654386" }
}

releases_to_keep = 10    # releases per repository; older ones are deleted
force_delete     = false # a destroy stops if images are left, so they are not lost by accident
