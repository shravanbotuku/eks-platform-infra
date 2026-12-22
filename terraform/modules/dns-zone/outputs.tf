output "zone_name" {
  description = "Name of the zone."
  value       = aws_route53_zone.platform.name
}

output "name_servers" {
  description = "Name servers to put in the NS record at the parent domain."
  value       = aws_route53_zone.platform.name_servers
}
