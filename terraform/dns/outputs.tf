output "zone_name" {
  description = "Name of the zone."
  value       = module.dns_zone.zone_name
}

output "name_servers" {
  description = "Put these in one NS record for the zone at the parent domain's DNS host."
  value       = module.dns_zone.name_servers
}
