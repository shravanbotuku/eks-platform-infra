module "dns_zone" {
  source = "../modules/dns-zone"

  name_prefix = "${var.project}-${var.environment}"
  zone_name   = var.zone_name
}
