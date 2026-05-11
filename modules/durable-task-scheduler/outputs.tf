output "id" {
  description = "Resource ID of the DTS scheduler"
  value       = azapi_resource.scheduler.id
}

output "name" {
  description = "Name of the DTS scheduler"
  value       = azapi_resource.scheduler.name
}

output "task_hub_name" {
  description = "Name of the created Task Hub"
  value       = azapi_resource.task_hub.name
}

output "task_hub_id" {
  description = "Resource ID of the Task Hub"
  value       = azapi_resource.task_hub.id
}

output "endpoint" {
  description = "DTS endpoint URL (used by the Function App via DURABLE_TASK_SCHEDULER_CONNECTION_STRING)"
  value       = azapi_resource.scheduler.output.properties.endpoint
}
