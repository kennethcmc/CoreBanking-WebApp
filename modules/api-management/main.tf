resource "azurerm_api_management" "this" {
  name                = var.name
  location            = var.location
  resource_group_name = var.resource_group_name
  publisher_name      = var.publisher_name
  publisher_email     = var.publisher_email
  sku_name            = var.sku_name

  identity {
    type = "SystemAssigned"
  }

  tags = var.tags
}

# -----------------------------------------------------------------------
# API — SAGA Trigger
# -----------------------------------------------------------------------
resource "azurerm_api_management_api" "saga" {
  name                  = "saga-api"
  resource_group_name   = var.resource_group_name
  api_management_name   = azurerm_api_management.this.name
  revision              = "1"
  display_name          = "SAGA Demo API"
  path                  = "saga"
  protocols             = ["https"]
  subscription_required = var.subscription_required
  description           = "Publishes messages to the SAGA Service Bus queue to trigger Durable Function orchestrations."
}

# POST /trigger — accepts a JSON payload and enqueues it
resource "azurerm_api_management_api_operation" "trigger" {
  operation_id        = "trigger-saga"
  api_name            = azurerm_api_management_api.saga.name
  api_management_name = azurerm_api_management.this.name
  resource_group_name = var.resource_group_name
  display_name        = "Trigger SAGA Orchestration"
  method              = "POST"
  url_template        = "/trigger"
  description         = "Enqueues a message that starts a new SAGA orchestration. Returns 202 Accepted immediately."

  response {
    status_code = 202
    description = "Message accepted — orchestration started asynchronously."
  }

  response {
    status_code = 400
    description = "Bad request — invalid JSON payload."
  }
}

# Build optional policy blocks (empty string = block omitted from the policy XML)
locals {
  ip_filter_block = length(var.allowed_caller_cidrs) > 0 ? join("\n        ", concat(
    ["<ip-filter action=\"allow\">"],
    [for cidr in var.allowed_caller_cidrs : "    <address-range from=\"${split("/", cidr)[0]}\" to=\"${split("/", cidr)[0]}\" />"],
    ["</ip-filter>"]
  )) : ""

  jwt_validation_block = var.azure_ad_tenant_id != "" ? join("\n        ", [
    "<validate-jwt header-name=\"Authorization\" failed-validation-httpcode=\"401\" failed-validation-error-message=\"Unauthorized: valid Azure AD token required.\">",
    "    <openid-config url=\"https://login.microsoftonline.com/${var.azure_ad_tenant_id}/v2.0/.well-known/openid-configuration\" />",
    "    <audiences>",
    "        <audience>${var.azure_ad_audience}</audience>",
    "    </audiences>",
    "</validate-jwt>"
  ]) : ""
}

# Inbound policy: (IP filter) → (JWT validation) → MI token → Service Bus → 202
resource "azurerm_api_management_api_operation_policy" "trigger" {
  api_name            = azurerm_api_management_api.saga.name
  api_management_name = azurerm_api_management.this.name
  resource_group_name = var.resource_group_name
  operation_id        = azurerm_api_management_api_operation.trigger.operation_id

  xml_content = templatefile("${path.module}/policies/trigger_to_servicebus.xml", {
    service_bus_namespace = var.service_bus_namespace
    queue_name            = var.queue_name
    ip_filter_block       = local.ip_filter_block
    jwt_validation_block  = local.jwt_validation_block
  })
}
