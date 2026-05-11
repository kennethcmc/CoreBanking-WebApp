output "id" {
  description = "Resource ID of the APIM instance"
  value       = azurerm_api_management.this.id
}

output "name" {
  description = "Name of the APIM instance"
  value       = azurerm_api_management.this.name
}

output "gateway_url" {
  description = "Base URL of the APIM gateway — append /saga/trigger for the SAGA endpoint"
  value       = azurerm_api_management.this.gateway_url
}

output "trigger_url" {
  description = "Full URL to trigger a SAGA orchestration via POST"
  value       = "${azurerm_api_management.this.gateway_url}/saga/trigger"
}

output "identity_principal_id" {
  description = "Principal ID of the APIM System Assigned Managed Identity (used for role assignments)"
  value       = azurerm_api_management.this.identity[0].principal_id
}
