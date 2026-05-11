resource "azurerm_container_group" "this" {
  name                = var.name
  location            = var.location
  resource_group_name = var.resource_group_name
  os_type             = "Linux"
  restart_policy      = var.restart_policy
  ip_address_type     = "Private"
  subnet_ids          = [var.subnet_id]
  tags                = var.tags

  identity {
    type         = "UserAssigned"
    identity_ids = [var.identity_id]
  }

  image_registry_credential {
    server                    = var.registry_server
    user_assigned_identity_id = var.identity_id
  }

  dynamic "diagnostics" {
    for_each = var.log_analytics_workspace_id != "" ? [1] : []
    content {
      log_analytics {
        workspace_id  = var.log_analytics_workspace_id
        workspace_key = var.log_analytics_workspace_key
      }
    }
  }

  container {
    name   = var.container_name
    image  = var.image
    cpu    = var.cpu
    memory = var.memory

    dynamic "ports" {
      for_each = var.ports
      content {
        port     = ports.value
        protocol = "TCP"
      }
    }

    environment_variables        = var.env_vars
    secure_environment_variables = var.secure_env_vars

    dynamic "volume" {
      for_each = length(var.secret_volume) > 0 ? [1] : []
      content {
        name       = "cert-volume"
        mount_path = var.secret_volume_mount_path
        read_only  = true
        secret     = var.secret_volume
      }
    }
  }
}
