output "id" {
  description = "The Resource ID of the Container App Job"
  value       = azurerm_container_app_job.this.id
}

output "name" {
  description = "The name of the Container App Job"
  value       = azurerm_container_app_job.this.name
}

output "identity_principal_id" {
  description = "The Principal ID of the Job's Managed Identity (if enabled)"
  value       = azurerm_container_app_job.this.identity[*].principal_id
}
