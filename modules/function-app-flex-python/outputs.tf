output "id" {
  description = "Resource ID of the Function App"
  value       = azurerm_function_app_flex_consumption.this.id
}

output "name" {
  description = "Name of the Function App"
  value       = azurerm_function_app_flex_consumption.this.name
}

output "default_hostname" {
  description = "Default hostname of the Function App"
  value       = azurerm_function_app_flex_consumption.this.default_hostname
}

output "identity_principal_id" {
  description = "Principal ID of the Function App's System Assigned Managed Identity"
  value       = azurerm_function_app_flex_consumption.this.identity[0].principal_id
}

output "service_plan_id" {
  description = "Resource ID of the App Service Plan"
  value       = azurerm_service_plan.this.id
}
