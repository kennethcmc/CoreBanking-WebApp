output "id" {
  description = "The ID of the Container App"
  value       = azurerm_container_app.this.id
}

output "name" {
  description = "The name of the Container App"
  value       = azurerm_container_app.this.name
}

output "fqdn" {
  description = "The main static FQDN (Application URL) of the Container App"
  value       = azurerm_container_app.this.ingress[0].fqdn
}

output "identity_principal_id" {
  description = "The Principal ID of the System Assigned Managed Identity"
  # Use the safe navigation operator [*] in case identity isn't enabled yet
  value       = azurerm_container_app.this.identity[*].principal_id
}
