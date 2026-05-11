output "id" {
  description = "The ID of the Container Group"
  value       = azurerm_container_group.this.id
}

output "name" {
  description = "The name of the Container Group"
  value       = azurerm_container_group.this.name
}

output "ip_address" {
  description = "The private IP address assigned to the container group"
  value       = azurerm_container_group.this.ip_address
}

output "fqdn" {
  description = "The FQDN of the container group (null when private)"
  value       = azurerm_container_group.this.fqdn
}
