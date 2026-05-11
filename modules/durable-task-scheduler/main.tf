# Durable Task Scheduler (DTS) — managed backend for Durable Functions.
# Implemented via the AzAPI provider because `azurerm` does not yet expose
# `azurerm_durable_task_scheduler` (as of azurerm 4.x).
# Reference: Microsoft.DurableTask/schedulers ARM resource type.

data "azurerm_resource_group" "this" {
  name = var.resource_group_name
}

resource "azapi_resource" "scheduler" {
  type      = "Microsoft.DurableTask/schedulers@2024-10-01-preview"
  name      = var.name
  location  = var.location
  parent_id = data.azurerm_resource_group.this.id
  tags      = var.tags

  body = {
    properties = {
      ipAllowlist = var.ip_allowlist
      sku = {
        name     = var.sku_name
        capacity = var.sku_capacity
      }
    }
  }

  response_export_values = ["properties.endpoint"]
}

resource "azapi_resource" "task_hub" {
  type      = "Microsoft.DurableTask/schedulers/taskHubs@2024-10-01-preview"
  name      = var.task_hub_name
  parent_id = azapi_resource.scheduler.id

  body = {
    properties = {}
  }

  response_export_values = ["properties"]
}
