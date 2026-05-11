output "name" {
  value = azurerm_linux_web_app.app.name
}

output "default_hostname" {
  value = azurerm_linux_web_app.app.default_hostname
}

output "identity_principal_id" {
  value = azurerm_linux_web_app.app.identity[0].principal_id
}

output "id" {
  description = "The ID of the App Service"
  value       = azurerm_linux_web_app.app.id
}
