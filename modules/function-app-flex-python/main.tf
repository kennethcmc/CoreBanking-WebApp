# Python Function App on Flex Consumption plan (FC1).
# Flex Consumption is Microsoft's recommended plan for new Python workloads:
#   - Scales to zero (pay per execution)
#   - Fast cold starts
#   - Supports Durable Task Scheduler backend
# Reference: https://learn.microsoft.com/en-us/azure/azure-functions/flex-consumption-plan

resource "azurerm_service_plan" "this" {
  name                = var.service_plan_name
  location            = var.location
  resource_group_name = var.resource_group_name
  os_type             = "Linux"
  sku_name            = "FC1"
  tags                = var.tags
}

# Deployment package container — Flex Consumption stores the function zip here.
resource "azurerm_storage_container" "deployments" {
  name                  = var.deployment_container_name
  storage_account_id    = var.storage_account_id
  container_access_type = "private"
}

resource "azurerm_function_app_flex_consumption" "this" {
  name                = var.function_app_name
  location            = var.location
  resource_group_name = var.resource_group_name
  service_plan_id     = azurerm_service_plan.this.id

  storage_container_type      = "blobContainer"
  storage_container_endpoint  = "${var.storage_account_primary_blob_endpoint}${azurerm_storage_container.deployments.name}"
  storage_authentication_type = "SystemAssignedIdentity"

  runtime_name    = "python"
  runtime_version = var.python_version

  maximum_instance_count = var.maximum_instance_count
  instance_memory_in_mb  = var.instance_memory_in_mb

  identity {
    type = "SystemAssigned"
  }

  # Merge caller-provided app_settings with the MI-based AzureWebJobsStorage config.
  #
  # We use the strict URI-based pattern (__blobServiceUri, etc.) combined with
  # __credential = managedidentity. This prevents MAC signature authentication
  # errors and forces the Functions runtime to use RBAC for its internal storage.
  app_settings = merge(
    var.app_settings,
    {
      # Identity-based connection: runtime uses the function's System Assigned MI.
      # AzureWebJobsStorage__accountName tells the runtime which account to use.
      # AzureWebJobsStorage itself is managed via lifecycle.ignore_changes (set to ""
      # manually to prevent Azure's broken auto-injection from taking precedence).
      "AzureWebJobsStorage__accountName" = var.storage_account_name
      "AzureWebJobsStorage__credential"  = "managedidentity"
    },
  )

  # Inject the Function App into your delegated subnet.
  # vnet_route_all_enabled = true (below) ensures ALL outbound traffic routes through
  # the VNet — the function accesses Storage, DTS, and Service Bus via private endpoints.
  # Public inbound access remains enabled for the SCM deployment endpoint (required by
  # hosted ADO agents). Since there are no HTTP triggers, nothing is callable from outside.
  virtual_network_subnet_id = var.function_delegated_subnet_id

  site_config {
    application_insights_connection_string = var.app_insights_connection_string
    vnet_route_all_enabled                 = true
  }

  tags = var.tags

  # `deploymentHash` tag is owned by the CI/CD pipeline (set after each successful zip deploy
  # to skip redundant re-deploys on subsequent pipeline runs). Terraform must not overwrite it.
  lifecycle {
    ignore_changes = [
      tags["deploymentHash"],
      tags["hidden-link: /app-insights-resource-id"],
      # Azure Flex Consumption auto-injects AzureWebJobsStorage with "AccountKey=;" (broken when
      # keys are disabled). We set it to "" manually so the runtime falls through to __accountName.
      # Ignore here so Terraform doesn't delete it (causing Azure to re-inject the broken value).
      app_settings["AzureWebJobsStorage"],
    ]
  }
}
