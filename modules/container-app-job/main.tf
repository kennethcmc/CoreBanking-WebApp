resource "azurerm_container_app_job" "this" {
  name                         = var.name
  location                     = var.location
  resource_group_name          = var.resource_group_name
  container_app_environment_id = var.environment_id

  # Job Specific Settings
  replica_timeout_in_seconds = var.replica_timeout
  replica_retry_limit        = var.replica_retry_limit

  # If trigger_type is "Manual", create this block
  dynamic "manual_trigger_config" {
    for_each = var.trigger_type == "Manual" ? [1] : []
    content {
      parallelism              = 1
      replica_completion_count = 1
    }
  }

  # If trigger_type is "Schedule", create this block
  dynamic "schedule_trigger_config" {
    for_each = var.trigger_type == "Schedule" ? [1] : []
    content {
      cron_expression          = var.cron_expression
      parallelism              = 1
      replica_completion_count = 1
    }
  }

  template {
    container {
      name   = var.name
      image  = var.image
      cpu    = var.cpu
      memory = var.memory

      dynamic "env" {
        for_each = var.env_vars
        content {
          name  = env.key
          value = env.value
        }
      }
    }
  }

  # Identity for ACR Pull
  identity {
    type         = "UserAssigned"
    identity_ids = [var.identity_id]
  }

  registry {
    server   = var.registry_server
    identity = var.identity_id
  }

  lifecycle {
    ignore_changes = [
      workload_profile_name
    ]
  }

  tags = var.tags
}
