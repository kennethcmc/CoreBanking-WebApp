resource "azurerm_container_app" "this" {
  name                         = var.name
  container_app_environment_id = var.environment_id
  resource_group_name          = var.resource_group_name
  revision_mode                = "Single"
  tags = var.tags

  identity {
    type         = "UserAssigned"
    identity_ids = [var.identity_id]
  }
  template {
    min_replicas = var.min_replicas
    max_replicas = var.max_replicas
    container {
      name   = var.name
      image  = var.image
      cpu    = var.cpu
      memory = var.memory

      # Dynamic Environment Variables
      dynamic "env" {
        for_each = var.env_vars
        content {
          name  = env.key
          value = env.value
        }
      }

      # Add Readiness Probe
      readiness_probe {
        transport               = "TCP"
        port                    = var.target_port
        initial_delay           = var.probe_initial_delay
        interval_seconds        = 10
        timeout                 = 5
        success_count_threshold = 1
        failure_count_threshold = 3
      }
    }
  }

  ingress {
    # "External" here means "exposed to the VNet" because the Environment is Internal.
    # If set to false, it would only be visible to other containers in the SAME app environment.
    external_enabled = true 
    target_port      = var.target_port
    transport        = "tcp" 
    traffic_weight {
      percentage      = 100
      latest_revision = true
    }
  }

  # Configure Registry to use the Identity
  registry {
    server   = var.registry_server
    identity = var.identity_id
  }

  lifecycle {
    ignore_changes = [
      workload_profile_name
    ]
  }
}
