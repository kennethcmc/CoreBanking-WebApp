data "terraform_remote_state" "infra" {
  backend = "azurerm"
  config = {
    resource_group_name  = "tfstate-rg-azu-dev"
    storage_account_name = "tfstatestgaccdev001"
    container_name       = "tfstate"
    key                  = "lzazu-uat.hub.tfstate"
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

  webapp_tags = merge(var.tags, {
    project_id = var.project_id
    costcenter = var.costcenter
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
  name                = "id-aca-cb-backend-uat"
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

  image           = "${data.terraform_remote_state.infra.outputs.acr_login_server}/${each.value.image_repo}:${var.image_tags[each.key]}"
  registry_server = data.terraform_remote_state.infra.outputs.acr_login_server
  identity_id     = azurerm_user_assigned_identity.backend_identity[0].id
  cpu             = each.value.cpu
  memory          = each.value.memory
  target_port     = each.value.port
  env_vars        = each.value.env_vars
  min_replicas    = each.value.min_replicas
  max_replicas    = each.value.max_replicas
  depends_on      = [azurerm_role_assignment.backend_acr_pull]
  tags            = local.webapp_tags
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
  name                = "id-aci-cb-backend-uat"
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

  name                        = each.value.name
  container_name              = each.value.container_name
  location                    = var.location
  resource_group_name         = data.terraform_remote_state.infra.outputs.resource_group
  subnet_id                   = data.terraform_remote_state.infra.outputs.subnet_ids[var.aci_subnet_key]
  identity_id                 = azurerm_user_assigned_identity.aci_identity[0].id
  registry_server             = data.terraform_remote_state.infra.outputs.acr_login_server
  image                       = "${data.terraform_remote_state.infra.outputs.acr_login_server}/${each.value.image_repo}:${var.image_tags[each.key]}"
  cpu                         = each.value.cpu
  memory                      = each.value.memory
  ports                       = each.value.ports
  env_vars                    = each.value.env_vars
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
