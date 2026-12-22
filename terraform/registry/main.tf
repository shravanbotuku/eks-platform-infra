module "service_registry" {
  source = "../modules/service-registry"

  name_prefix              = var.project
  github_oidc_provider_arn = data.aws_iam_openid_connect_provider.github.arn
  services                 = var.services
  releases_to_keep         = var.releases_to_keep
  force_delete             = var.force_delete
}
