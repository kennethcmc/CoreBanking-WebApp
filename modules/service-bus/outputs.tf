output "namespace_id" {
  description = "The ID of the Service Bus namespace"
  value       = azurerm_servicebus_namespace.this.id
}

output "namespace_name" {
  description = "The name of the Service Bus namespace"
  value       = azurerm_servicebus_namespace.this.name
}

output "endpoint" {
  description = "The Service Bus endpoint (e.g. sb://sb-cb-saga-dev.servicebus.windows.net/)"
  value       = azurerm_servicebus_namespace.this.endpoint
}

output "queue_ids" {
  description = "Map of queue keys to queue IDs"
  value       = { for k, q in azurerm_servicebus_queue.this : k => q.id }
}

output "queue_names" {
  description = "Map of queue keys to queue names"
  value       = { for k, q in azurerm_servicebus_queue.this : k => q.name }
}
