data "terraform_remote_state" "infra" {
  backend = "azurerm"
  config = {
    resource_group_name  = "tfstate-rg-azu-dev"
    storage_account_name = "tfstatestgaccdev001"
    container_name       = "tfstate"
    key                  = "lzazu-dev.hub.tfstate"
    use_azuread_auth     = true
  }
}

locals {
  # WebApp
  enable_web_app      = try(var.enable_web_app, false)
  container_apps_each = local.enable_web_app ? var.container_apps : {}
  # Backend ACA
  enable_aca    = try(var.enable_aca, false)
  aca_apps_each = local.enable_aca ? var.aca_apps : {}
  # Backend ACI (Envoy Kafka Proxy)
  enable_aci    = try(var.enable_aci, false)
  aci_apps_each = local.enable_aci ? var.aci_apps : {}
  # SAGA Demo (Durable Functions + DTS)
  enable_saga_demo      = try(var.enable_saga_demo, false)
  saga_storage_services = ["blob", "queue", "table"]

  webapp_tags = merge(var.tags, {
    project_id = var.project_id
    costcenter = var.costcenter
  })

  # SAGA demo uses a separate billing project/costcenter (ESB replacement initiative)
  saga_tags = merge(var.tags, {
    project_id = var.saga_project_id
    costcenter = var.saga_costcenter
  })

}

# WebApp
module "web_app_container" {
  source   = "../../modules/web-app"
  for_each = local.container_apps_each
  name     = each.value.name
  location = var.location
  # Use remote state 
  resource_group_name = data.terraform_remote_state.infra.outputs.resource_group
  service_plan_id     = data.terraform_remote_state.infra.outputs.app_service_plan_ids[each.value.asp_key]
  subnet_id           = data.terraform_remote_state.infra.outputs.subnet_ids[each.value.webapp_subnet_key]

  docker_image_name   = "${each.value.image_repo}:${var.image_tags[each.key]}"
  docker_registry_url = "https://${data.terraform_remote_state.infra.outputs.acr_login_server}"
  container_port      = each.value.port
  app_settings = merge(
    try(each.value.app_settings, {}),
    each.value.connect_to_redis ? {
      "REDIS_HOST" = try(module.backend_apps["redis"].fqdn, "")
      "REDIS_PORT" = "6379"
    } : {},
    each.value.connect_to_db ? {
      "DB_HOST" = try(module.backend_apps["mariadb"].fqdn, "")
    } : {}
  )

  public_network_access_enabled = true
  https_only                    = true
  http2_enabled                 = true
  minimum_tls_version           = "1.2"
  ftps_state                    = "Disabled"
  always_on                     = true
  allowed_ips                   = each.value.restrict_ip_access ? var.allowed_gbc_source_cidrs : []
  log_analytics_workspace_id    = data.terraform_remote_state.infra.outputs.log_analytics_workspace_ids[var.log_analytics_name]
  tags                          = local.webapp_tags
}

resource "azurerm_role_assignment" "webapp_acr_pull" {
  for_each             = module.web_app_container
  scope                = data.terraform_remote_state.infra.outputs.acr_id
  role_definition_name = "AcrPull"
  principal_id         = each.value.identity_principal_id
}

# Backend Azure Container Apps
resource "azurerm_container_app_environment" "env" {
  count                          = local.enable_aca ? 1 : 0
  name                           = var.aca_env_name
  location                       = var.location
  resource_group_name            = data.terraform_remote_state.infra.outputs.resource_group
  infrastructure_subnet_id       = data.terraform_remote_state.infra.outputs.subnet_ids[var.aca_subnet_key]
  internal_load_balancer_enabled = true
  lifecycle {
    ignore_changes = [
      infrastructure_resource_group_name,
      workload_profile
    ]
  }
  log_analytics_workspace_id = data.terraform_remote_state.infra.outputs.log_analytics_workspace_ids[var.log_analytics_name]
  tags                       = local.webapp_tags
}
resource "azurerm_user_assigned_identity" "backend_identity" {
  count               = local.enable_aca ? 1 : 0
  location            = var.location
  name                = "id-aca-cb-backend-dev"
  resource_group_name = data.terraform_remote_state.infra.outputs.resource_group
  tags                = local.webapp_tags
}
resource "azurerm_role_assignment" "backend_acr_pull" {
  count                = local.enable_aca ? 1 : 0
  scope                = data.terraform_remote_state.infra.outputs.acr_id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_user_assigned_identity.backend_identity[0].principal_id
}

module "backend_apps" {
  source   = "../../modules/container-app"
  for_each = local.aca_apps_each

  name                = each.value.name
  resource_group_name = data.terraform_remote_state.infra.outputs.resource_group
  environment_id      = azurerm_container_app_environment.env[0].id

  # Look up the image tag by image_repo name (hyphen → underscore) rather than
  # each.key, so multiple ACI apps sharing the same Docker image (e.g. node1 and
  # node2 both using "kafka-proxy") resolve to the same pipeline-built tag.
  # Falls back to "latest" when image_tags is empty (local plan without pipeline-computed tags).
  image               = "${data.terraform_remote_state.infra.outputs.acr_login_server}/${each.value.image_repo}:${try(var.image_tags[replace(each.value.image_repo, "-", "_")], "latest")}"
  registry_server     = data.terraform_remote_state.infra.outputs.acr_login_server
  identity_id         = azurerm_user_assigned_identity.backend_identity[0].id
  cpu                 = each.value.cpu
  memory              = each.value.memory
  target_port         = each.value.port
  env_vars            = each.value.env_vars
  min_replicas        = each.value.min_replicas
  max_replicas        = each.value.max_replicas
  probe_initial_delay = each.value.probe_initial_delay
  depends_on          = [azurerm_role_assignment.backend_acr_pull]
  tags                = local.webapp_tags
}

module "aca_dns" {
  source              = "../../modules/private-dns"
  count               = local.enable_aca ? 1 : 0
  resource_group_name = data.terraform_remote_state.infra.outputs.resource_group
  domain_name         = azurerm_container_app_environment.env[0].default_domain
  dns_record_ip       = azurerm_container_app_environment.env[0].static_ip_address
  vnet_id             = data.terraform_remote_state.infra.outputs.vnet_id
  tags                = local.webapp_tags

}

# Backend Azure Container Job
module "aca_jobs" {
  source   = "../../modules/container-app-job"
  for_each = local.enable_aca ? var.aca_jobs : {}

  name                = each.value.name
  location            = var.location
  resource_group_name = data.terraform_remote_state.infra.outputs.resource_group
  environment_id      = azurerm_container_app_environment.env[0].id

  image           = "${data.terraform_remote_state.infra.outputs.acr_login_server}/${each.value.image_repo}:${var.image_tags[each.key]}"
  registry_server = data.terraform_remote_state.infra.outputs.acr_login_server
  identity_id     = azurerm_user_assigned_identity.backend_identity[0].id
  cpu             = each.value.cpu
  memory          = each.value.memory
  replica_timeout = each.value.replica_timeout
  env_vars        = each.value.env_vars
  trigger_type    = "Manual"
  tags            = local.webapp_tags
  depends_on      = [azurerm_role_assignment.backend_acr_pull]
}

# Azure Container Instances (Kafka Proxy) — multi-port support
data "azurerm_client_config" "current" {}

data "azurerm_log_analytics_workspace" "aci" {
  count               = local.enable_aci && var.aci_log_analytics_name != "" ? 1 : 0
  name                = var.aci_log_analytics_name
  resource_group_name = data.terraform_remote_state.infra.outputs.resource_group
}

# Key Vault for TLS certs / secrets
module "kv_cb" {
  source              = "../../modules/key-vault"
  count               = local.enable_aci && var.kv_cb_name != "" ? 1 : 0
  name                = var.kv_cb_name
  location            = var.location
  resource_group_name = data.terraform_remote_state.infra.outputs.resource_group
  tags                = local.webapp_tags
}

# Allow the Terraform service principal to read secrets at plan/apply time
resource "azurerm_role_assignment" "kv_cb_tf_reader" {
  count                = local.enable_aci && var.kv_cb_name != "" ? 1 : 0
  scope                = module.kv_cb[0].id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = data.azurerm_client_config.current.object_id
}

# Fetch cert + key from Key Vault (only when certs are uploaded and flag is set)
data "azurerm_key_vault_secret" "aci_cert" {
  count        = local.enable_aci && var.aci_use_kv_cert ? 1 : 0
  name         = var.aci_cert_secret_name
  key_vault_id = module.kv_cb[0].id
  depends_on   = [azurerm_role_assignment.kv_cb_tf_reader]
}

data "azurerm_key_vault_secret" "aci_key" {
  count        = local.enable_aci && var.aci_use_kv_cert ? 1 : 0
  name         = var.aci_key_secret_name
  key_vault_id = module.kv_cb[0].id
  depends_on   = [azurerm_role_assignment.kv_cb_tf_reader]
}

resource "azurerm_user_assigned_identity" "aci_identity" {
  count               = local.enable_aci ? 1 : 0
  location            = var.location
  name                = "id-aci-cb-backend-dev"
  resource_group_name = data.terraform_remote_state.infra.outputs.resource_group
  tags                = local.webapp_tags
}

resource "azurerm_role_assignment" "aci_acr_pull" {
  count                = local.enable_aci ? 1 : 0
  scope                = data.terraform_remote_state.infra.outputs.acr_id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_user_assigned_identity.aci_identity[0].principal_id
}

module "aci_apps" {
  source   = "../../modules/container-instance"
  for_each = local.aci_apps_each

  name                = each.value.name
  container_name      = each.value.container_name
  location            = var.location
  resource_group_name = data.terraform_remote_state.infra.outputs.resource_group
  subnet_id           = data.terraform_remote_state.infra.outputs.subnet_ids[var.aci_subnet_key]
  identity_id         = azurerm_user_assigned_identity.aci_identity[0].id
  registry_server     = data.terraform_remote_state.infra.outputs.acr_login_server
  # Look up the image tag by image_repo name (hyphen → underscore) rather than
  # each.key, so multiple ACI apps sharing the same Docker image (e.g. node1 and
  # node2 both using "kafka-proxy") resolve to the same pipeline-built tag.
  # Falls back to "latest" when image_tags is empty (local plan without pipeline-computed tags).
  image  = "${data.terraform_remote_state.infra.outputs.acr_login_server}/${each.value.image_repo}:${try(var.image_tags[replace(each.value.image_repo, "-", "_")], "latest")}"
  cpu    = each.value.cpu
  memory = each.value.memory
  ports  = each.value.ports
  # Merge the DNS resource group from Terraform data source so tfvars
  # only needs to specify the DNS_ZONE_NAME (the per-node part).
  env_vars = merge(
    each.value.env_vars,
    {
      DNS_RESOURCE_GROUP = data.terraform_remote_state.infra.outputs.resource_group
    }
  )
  secure_env_vars             = each.value.secure_env_vars
  log_analytics_workspace_id  = try(data.azurerm_log_analytics_workspace.aci[0].workspace_id, "")
  log_analytics_workspace_key = try(data.azurerm_log_analytics_workspace.aci[0].primary_shared_key, "")
  secret_volume = var.aci_use_kv_cert ? {
    "tls.crt" = base64encode(data.azurerm_key_vault_secret.aci_cert[0].value)
    "tls.key" = base64encode(data.azurerm_key_vault_secret.aci_key[0].value)
  } : {}
  tags       = local.webapp_tags
  depends_on = [azurerm_role_assignment.aci_acr_pull]
}

# Node 1 — dedicated DNS zone so node1 self-registers independently
module "aci_kafka_node1_dns" {
  source              = "../../modules/private-dns-dynamic"
  count               = local.enable_aci ? 1 : 0
  resource_group_name = data.terraform_remote_state.infra.outputs.resource_group
  domain_name         = var.kafka_proxy_node1_domain_name
  initial_ip          = var.kafka_proxy_initial_ip
  vnet_id             = data.terraform_remote_state.infra.outputs.vnet_id
  tags                = local.webapp_tags
}

resource "azurerm_role_assignment" "aci_dns_contributor_node1" {
  count                = local.enable_aci ? 1 : 0
  scope                = module.aci_kafka_node1_dns[0].zone_id
  role_definition_name = "Private DNS Zone Contributor"
  principal_id         = azurerm_user_assigned_identity.aci_identity[0].principal_id
}

# Node 2 — dedicated DNS zone so node2 self-registers independently
module "aci_kafka_node2_dns" {
  source              = "../../modules/private-dns-dynamic"
  count               = local.enable_aci ? 1 : 0
  resource_group_name = data.terraform_remote_state.infra.outputs.resource_group
  domain_name         = var.kafka_proxy_node2_domain_name
  initial_ip          = var.kafka_proxy_initial_ip
  vnet_id             = data.terraform_remote_state.infra.outputs.vnet_id
  tags                = local.webapp_tags
}

resource "azurerm_role_assignment" "aci_dns_contributor_node2" {
  count                = local.enable_aci ? 1 : 0
  scope                = module.aci_kafka_node2_dns[0].zone_id
  role_definition_name = "Private DNS Zone Contributor"
  principal_id         = azurerm_user_assigned_identity.aci_identity[0].principal_id
}

# ---------------------------------------------------------------------------
# SAGA Demo (Durable Functions + DTS) — Step 1: core infra (language-agnostic)
# ---------------------------------------------------------------------------
module "saga_service_bus" {
  source              = "../../modules/service-bus"
  count               = local.enable_saga_demo ? 1 : 0
  namespace_name      = var.saga_sb_namespace_name
  location            = var.location
  resource_group_name = data.terraform_remote_state.infra.outputs.saga_resource_group_name
  sku                 = var.saga_sb_sku
  queues              = var.saga_queues
  tags                = local.saga_tags
}

resource "azurerm_storage_account" "saga" {
  count               = local.enable_saga_demo ? 1 : 0
  name                = var.saga_storage_account_name
  resource_group_name = data.terraform_remote_state.infra.outputs.saga_resource_group_name
  location            = var.location

  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  account_kind                    = "StorageV2"
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false

  # Disable SAS/key authentication — only Azure AD (Managed Identity) allowed.
  # This is the primary security control: even with public network access, callers
  # without a valid Azure AD token + Storage Blob Data Contributor role cannot
  # read or write any data.
  shared_access_key_enabled = false

  # Public network access on so Microsoft-hosted ADO agents can upload the
  # deployment zip via Azure AD auth. The function app reads from storage via
  # its private endpoint regardless of this setting. Self-hosted ADO agent in
  # the VNet would allow setting this to false for production hardening.
  public_network_access_enabled = true

  # Explicit Allow-all to guarantee Terraform overwrites any previously-applied
  # Deny rules. Without this block Terraform may leave the Azure-side rule set
  # untouched when transitioning from a Deny configuration.
  network_rules {
    default_action = "Allow"
    bypass         = ["AzureServices", "Logging", "Metrics"]
  }

  tags = local.saga_tags
}

resource "azurerm_application_insights" "saga" {
  count               = local.enable_saga_demo ? 1 : 0
  name                = var.saga_app_insights_name
  location            = var.location
  resource_group_name = data.terraform_remote_state.infra.outputs.saga_resource_group_name
  application_type    = "web"
  workspace_id        = data.terraform_remote_state.infra.outputs.log_analytics_workspace_ids[var.log_analytics_name]
  tags                = local.saga_tags
}

# Create a Private Endpoint for each service
resource "azurerm_private_endpoint" "saga_storage" {
  for_each = local.enable_saga_demo ? toset(local.saga_storage_services) : []

  name                = "pe-${var.saga_storage_account_name}-${each.key}-dev"
  location            = var.location
  resource_group_name = data.terraform_remote_state.infra.outputs.saga_resource_group_name
  subnet_id           = data.terraform_remote_state.infra.outputs.subnet_ids[var.saga_pe_subnet_key]

  private_service_connection {
    name                           = "psc-saga-${each.key}"
    private_connection_resource_id = azurerm_storage_account.saga[0].id
    subresource_names              = [each.key]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name = "default"
    private_dns_zone_ids = [
      data.terraform_remote_state.infra.outputs.private_dns_zone_ids["privatelink.${each.key}.core.windows.net"]
    ]
  }

  # Tags are applied to the PE and propagated to the auto-created NIC by Azure.
  tags = local.saga_tags
}
# ---------------------------------------------------------------------------
# SAGA Demo — Step 2: Durable Task Scheduler (DTS) + Task Hub
# ---------------------------------------------------------------------------
module "saga_dts" {
  source              = "../../modules/durable-task-scheduler"
  count               = local.enable_saga_demo ? 1 : 0
  name                = var.saga_dts_name
  location            = var.location
  resource_group_name = data.terraform_remote_state.infra.outputs.saga_resource_group_name
  task_hub_name       = var.saga_task_hub_name
  tags                = local.saga_tags
}

# ---------------------------------------------------------------------------
# SAGA Demo — Step 2: Python Function App (Flex Consumption)
# ---------------------------------------------------------------------------
module "saga_function_app" {
  source                                 = "../../modules/function-app-flex-python"
  count                                  = local.enable_saga_demo ? 1 : 0
  function_delegated_subnet_id           = data.terraform_remote_state.infra.outputs.subnet_ids[var.saga_func_subnet_key]
  function_app_name                      = var.saga_function_app_name
  service_plan_name                      = var.saga_service_plan_name
  location                               = var.location
  resource_group_name                    = data.terraform_remote_state.infra.outputs.saga_resource_group_name
  storage_account_id                     = azurerm_storage_account.saga[0].id
  storage_account_name                   = azurerm_storage_account.saga[0].name
  storage_account_primary_blob_endpoint  = azurerm_storage_account.saga[0].primary_blob_endpoint
  storage_account_primary_queue_endpoint = azurerm_storage_account.saga[0].primary_queue_endpoint
  storage_account_primary_table_endpoint = azurerm_storage_account.saga[0].primary_table_endpoint
  python_version                         = "3.11"
  app_insights_connection_string         = azurerm_application_insights.saga[0].connection_string
  app_settings = {
    # Service Bus trigger uses managed identity (no connection string needed).
    # The "__fullyQualifiedNamespace" suffix is the Functions-runtime convention for MI-based SB triggers.
    "ServiceBusConnection__fullyQualifiedNamespace" = "${module.saga_service_bus[0].namespace_name}.servicebus.windows.net"
    "SAGA_QUEUE_NAME"                               = module.saga_service_bus[0].queue_names["saga_trigger"]

    # DTS backend configuration
    "TASKHUB_NAME"                             = module.saga_dts[0].task_hub_name
    "DURABLE_TASK_SCHEDULER_CONNECTION_STRING" = "Endpoint=${module.saga_dts[0].endpoint};Authentication=ManagedIdentity"
  }
  tags = local.saga_tags
}

# ---------------------------------------------------------------------------
# Role assignments — Function App managed identity → downstream resources
# ---------------------------------------------------------------------------

# ADO pipeline SP → Storage (Blob): upload the deployment zip during CI/CD.
# Uses Storage Blob Data Owner (already in the ABAC allowlist) so no infra
# team change is needed. data.azurerm_client_config.current.object_id resolves
# to the SP running Terraform (the same SP the pipeline authenticates as).
resource "azurerm_role_assignment" "saga_ado_storage_blob_upload" {
  count                = local.enable_saga_demo ? 1 : 0
  scope                = azurerm_storage_account.saga[0].id
  role_definition_name = "Storage Blob Data Owner"
  principal_id         = data.azurerm_client_config.current.object_id
}

# Function App → DTS: read/write task hub state
resource "azurerm_role_assignment" "saga_func_dts" {
  count                = local.enable_saga_demo ? 1 : 0
  scope                = module.saga_dts[0].id
  role_definition_name = "Durable Task Data Contributor"
  principal_id         = module.saga_function_app[0].identity_principal_id
}

# Function App → Service Bus: receive + process messages
resource "azurerm_role_assignment" "saga_func_sb_receiver" {
  count                = local.enable_saga_demo ? 1 : 0
  scope                = module.saga_service_bus[0].namespace_id
  role_definition_name = "Azure Service Bus Data Receiver"
  principal_id         = module.saga_function_app[0].identity_principal_id
}

# Function App → Storage (Blob): needed for Flex Consumption deployment package
# AND for the Functions runtime's internal `azure-webjobs-hosts` / `azure-webjobs-secrets` containers.
resource "azurerm_role_assignment" "saga_func_storage_blob_owner" {
  count                = local.enable_saga_demo ? 1 : 0
  scope                = azurerm_storage_account.saga[0].id
  role_definition_name = "Storage Blob Data Owner"
  principal_id         = module.saga_function_app[0].identity_principal_id
}

# Function App → Storage (Queue): needed by AzureWebJobsStorage__queueServiceUri
# for Durable Task queue operations and timer-trigger state.
resource "azurerm_role_assignment" "saga_func_storage_queue" {
  count                = local.enable_saga_demo ? 1 : 0
  scope                = azurerm_storage_account.saga[0].id
  role_definition_name = "Storage Queue Data Contributor"
  principal_id         = module.saga_function_app[0].identity_principal_id
}

# Function App → Storage (Table): needed by AzureWebJobsStorage__tableServiceUri
# for Functions runtime extension state.
resource "azurerm_role_assignment" "saga_func_storage_table" {
  count                = local.enable_saga_demo ? 1 : 0
  scope                = azurerm_storage_account.saga[0].id
  role_definition_name = "Storage Table Data Contributor"
  principal_id         = module.saga_function_app[0].identity_principal_id
}

# ---------------------------------------------------------------------------
# APIM — SAGA trigger gateway (HTTP → Service Bus → Durable Functions)
# ---------------------------------------------------------------------------
module "saga_apim" {
  source              = "../../modules/api-management"
  count               = local.enable_saga_demo && var.saga_apim_name != "" ? 1 : 0
  name                = var.saga_apim_name
  location            = var.location
  resource_group_name = data.terraform_remote_state.infra.outputs.saga_resource_group_name
  publisher_name      = var.saga_apim_publisher_name
  publisher_email     = var.saga_apim_publisher_email
  sku_name            = var.saga_apim_sku

  # Security
  subscription_required = true                             # always require subscription key
  allowed_caller_cidrs  = var.saga_apim_allowed_cidrs      # GBC office IPs
  azure_ad_tenant_id    = var.saga_apim_azure_ad_tenant_id # set for Level 3 JWT validation
  azure_ad_audience     = var.saga_apim_azure_ad_audience

  # Policy template variables — point APIM at the Service Bus queue
  service_bus_namespace = module.saga_service_bus[0].namespace_name
  queue_name            = module.saga_service_bus[0].queue_names["saga_trigger"]

  tags = local.saga_tags
}

# APIM MI → Service Bus: permission to publish messages
# NOTE: Azure Service Bus Data Sender (69a216fc-b8fb-44d8-bc22-1f3c2cd27a39) must be
# in the infra team's ABAC allowlist on the saga RG for this assignment to succeed.
resource "azurerm_role_assignment" "apim_sb_sender" {
  count                = local.enable_saga_demo && var.saga_apim_name != "" ? 1 : 0
  scope                = module.saga_service_bus[0].namespace_id
  role_definition_name = "Azure Service Bus Data Sender"
  principal_id         = module.saga_apim[0].identity_principal_id
}

output "web_apps" {
  description = "Deployed web apps with default hostnames."
  value = {
    for k, m in module.web_app_container :
    k => {
      name             = m.name
      default_hostname = m.default_hostname
    }
  }
}
output "aca_apps" {
  description = "Deployed backend container apps with internal FQDNs."
  value = {
    for k, m in module.backend_apps :
    k => {
      name = m.name
      fqdn = m.fqdn
    }
  }
}
output "aca_jobs" {
  description = "Deployed Container App Jobs"
  value = {
    for k, m in module.aca_jobs : k => {
      name = m.name
      id   = m.id
    }
  }
}
output "aci_apps" {
  description = "Deployed Azure Container Instances with private IPs."
  value = {
    for k, m in module.aci_apps : k => {
      name       = m.name
      ip_address = m.ip_address
    }
  }
}

output "saga_demo" {
  description = "SAGA demo resources (Service Bus, Storage, App Insights, DTS, Function App)"
  value = local.enable_saga_demo ? {
    service_bus_namespace = module.saga_service_bus[0].namespace_name
    service_bus_endpoint  = module.saga_service_bus[0].endpoint
    queues                = module.saga_service_bus[0].queue_names
    storage_account       = azurerm_storage_account.saga[0].name
    app_insights          = azurerm_application_insights.saga[0].name
    dts_name              = module.saga_dts[0].name
    dts_task_hub          = module.saga_dts[0].task_hub_name
    dts_endpoint          = module.saga_dts[0].endpoint
    function_app_name     = module.saga_function_app[0].name
    function_app_hostname = module.saga_function_app[0].default_hostname
    apim_name             = var.saga_apim_name != "" ? module.saga_apim[0].name : null
    apim_trigger_url      = var.saga_apim_name != "" ? module.saga_apim[0].trigger_url : null
  } : null
}
