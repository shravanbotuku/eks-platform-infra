# The GitHub OIDC provider is created once per account by the bootstrap root.
data "aws_iam_openid_connect_provider" "github" {
  url = "https://token.actions.githubusercontent.com"
}
