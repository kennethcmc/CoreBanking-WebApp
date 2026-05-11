resource "azurerm_linux_web_app" "app" {
  name                          = var.name
  location                      = var.location
  resource_group_name           = var.resource_group_name
  service_plan_id               = var.service_plan_id
  https_only                    = var.https_only
  public_network_access_enabled = var.public_network_access_enabled
  tags                          = var.tags

  identity {
    type = "SystemAssigned"
  }

  site_config {
    always_on                               = var.always_on
    http2_enabled                           = var.http2_enabled
    ftps_state                              = var.ftps_state
    minimum_tls_version                     = var.minimum_tls_version
    container_registry_use_managed_identity = true

    application_stack {
      docker_image_name   = var.docker_image_name
      docker_registry_url = var.docker_registry_url
    }
    ip_restriction_default_action = length(var.allowed_ips) > 0 ? "Deny" : "Allow"

    dynamic "ip_restriction" {
      for_each = var.allowed_ips
      content {
        name       = "Allow_GBC_IP_${ip_restriction.key}"
        ip_address = ip_restriction.value # Accepts "1.2.3.4" or "1.2.3.4/32"
        action     = "Allow"
        priority   = 100 + ip_restriction.key # Increments priority (100, 101, etc.)
      }
    }
  }

  # VNET Integration
  virtual_network_subnet_id = var.subnet_id

  app_settings = var.app_settings
}

# Stream diagnostics to Log Analytics
resource "azurerm_monitor_diagnostic_setting" "webapp_diag" {
  name                       = "${var.name}-diag"
  target_resource_id         = azurerm_linux_web_app.app.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "AppServiceConsoleLogs"
  }

  enabled_log {
    category = "AppServiceHTTPLogs"
  }

  enabled_metric {
    category = "AllMetrics"
  }
}
