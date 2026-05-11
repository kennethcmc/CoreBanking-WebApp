variable "subscription_id" { type = string }
variable "location" { type = string }
variable "image_tags" {
  description = "Map of tags for each application (calculated by pipeline)"
  type        = map(string)
  default     = {}
}

variable "enable_web_app" {
  description = "Enable or disable Frontend Web Apps"
  type        = bool
  default     = false
}
variable "enable_aca" {
  description = "Enable or disable Backend Container Apps (Redis/DB)"
  type        = bool
  default     = false
}
variable "enable_aci" {
  description = "Enable or disable Azure Container Instances (Envoy Kafka Proxy)"
  type        = bool
  default     = false
}

variable "aci_subnet_key" {
  description = "Remote-state subnet key for the ACI-delegated subnet"
  type        = string
  default     = ""
}

variable "aci_log_analytics_name" {
  description = "Log Analytics workspace name for ACI diagnostics (leave empty to disable logging)"
  type        = string
  default     = ""
}

variable "kv_cb_name" {
  description = "Key Vault name for the CB project (must be globally unique)"
  type        = string
  default     = ""
}

variable "aci_use_kv_cert" {
  description = "When true, fetch TLS cert/key from Key Vault and mount into ACI. When false, ACI uses its built-in self-signed cert."
  type        = bool
  default     = false
}

variable "aci_cert_secret_name" {
  description = "Key Vault secret name holding the TLS certificate PEM"
  type        = string
  default     = "kafka-proxy-cert"
}

variable "aci_key_secret_name" {
  description = "Key Vault secret name holding the TLS private key PEM"
  type        = string
  default     = "kafka-proxy-key"
}

# ---------------------------------------------------------------------------
# SAGA Demo (Durable Functions + DTS)
# ---------------------------------------------------------------------------
variable "enable_saga_demo" {
  description = "Enable or disable the SAGA demo stack (Service Bus, Function App, DTS)"
  type        = bool
  default     = false
}

variable "saga_sb_namespace_name" {
  description = "Service Bus namespace name for SAGA demo (globally unique)"
  type        = string
  default     = ""
}

variable "saga_sb_sku" {
  description = "Service Bus SKU for SAGA demo"
  type        = string
  default     = "Standard"
}

variable "saga_queues" {
  description = "Map of queues to create in the SAGA Service Bus namespace"
  type = map(object({
    name                      = string
    max_size_mb               = optional(number, 1024)
    default_ttl               = optional(string, "P14D")
    max_delivery_count        = optional(number, 10)
    dead_letter_on_expiration = optional(bool, true)
    lock_duration             = optional(string, "PT1M")
    duplicate_detection       = optional(bool, false)
  }))
  default = {}
}

variable "saga_storage_account_name" {
  description = "Storage account name for SAGA Function App (3-24 chars, lowercase alphanumeric only, globally unique)"
  type        = string
  default     = ""
}

variable "saga_app_insights_name" {
  description = "Application Insights instance name for SAGA Function App"
  type        = string
  default     = ""
}

variable "saga_dts_name" {
  description = "Durable Task Scheduler name for SAGA demo"
  type        = string
  default     = ""
}

variable "saga_task_hub_name" {
  description = "DTS Task Hub name (used by the orchestrator as hubName)"
  type        = string
  default     = "saga-demo-hub"
}

variable "saga_pe_subnet_key" {
  description = "Remote-state subnet key for the Storage Private Endpoints"
  type        = string
}

variable "saga_func_subnet_key" {
  description = "Remote-state subnet key for the Flex Consumption Function App"
  type        = string
}

variable "saga_function_app_name" {
  description = "SAGA Function App name (globally unique)"
  type        = string
  default     = ""
}

variable "saga_service_plan_name" {
  description = "App Service Plan name for SAGA Function App (Flex Consumption FC1)"
  type        = string
  default     = ""
}

# ---------------------------------------------------------------------------
# APIM (SAGA trigger gateway)
# ---------------------------------------------------------------------------
variable "saga_apim_name" {
  description = "APIM instance name (must be globally unique across Azure)"
  type        = string
  default     = ""
}

variable "saga_apim_publisher_name" {
  description = "Organisation name shown in the APIM developer portal"
  type        = string
  default     = "General Bank of Canada"
}

variable "saga_apim_publisher_email" {
  description = "Admin contact email for APIM notifications"
  type        = string
  default     = ""
}

variable "saga_apim_sku" {
  description = "APIM SKU — 'Consumption_0' (serverless, no VNet) or 'Developer_1' (VNet support, ~$50/mo)"
  type        = string
  default     = "Consumption_0"
}

variable "saga_apim_allowed_cidrs" {
  description = "CIDRs allowed to call the APIM gateway. Empty = allow all (not recommended)."
  type        = list(string)
  default     = []
}

variable "saga_apim_azure_ad_tenant_id" {
  description = "Azure AD tenant ID for JWT validation (Level 3 security). Leave empty to skip."
  type        = string
  default     = ""
}

variable "saga_apim_azure_ad_audience" {
  description = "App Registration client ID (audience) for JWT validation. Required with tenant_id."
  type        = string
  default     = ""
}

variable "aci_apps" {
  description = "Map of ACI container groups to deploy (multi-port supported)"
  type = map(object({
    name            = string
    container_name  = string
    image_repo      = string
    ports           = list(number)
    cpu             = number
    memory          = string
    env_vars        = optional(map(string), {})
    secure_env_vars = optional(map(string), {})
  }))
  default = {}
}

# --- Kafka Proxy Dynamic DNS Variables ---
variable "kafka_proxy_node1_domain_name" {
  description = "Private DNS zone for Kafka proxy node 1 (self-registers its own IP on boot)"
  type        = string
}

variable "kafka_proxy_node2_domain_name" {
  description = "Private DNS zone for Kafka proxy node 2 (self-registers its own IP on boot)"
  type        = string
}

variable "kafka_proxy_initial_ip" {
  description = "Placeholder IP for the A record created by Terraform. Container overwrites this on every boot."
  type        = string
  default     = "10.0.0.1"
}
variable "log_analytics_name" {
  description = "The name (key) of the Log Analytics Workspace in the Landing Zone remote state"
  type        = string
}

variable "container_apps" {
  description = "Map of container apps to deploy"
  type = map(object({
    name               = string
    image_repo         = string
    port               = number
    webapp_subnet_key  = string
    asp_key            = string
    app_settings       = map(string)
    connect_to_redis   = optional(bool, false)
    connect_to_db      = optional(bool, false)
    restrict_ip_access = optional(bool, false)
  }))
}

variable "allowed_gbc_source_cidrs" {
  type = list(string)
}

variable "aca_env_name" {
  description = "Name of the Azure Container Apps Environment"
  type        = string
}
variable "aca_subnet_key" {
  description = "The key of the subnet in the remote state outputs"
  type        = string
}

variable "aca_apps" {
  description = "Map of Backend Container Apps (Redis, MariaDB)"
  type = map(object({
    name                = string
    image_repo          = string
    port                = number
    cpu                 = number
    memory              = string
    min_replicas        = number
    max_replicas        = number
    env_vars            = map(string)
    probe_initial_delay = optional(number, 15)
  }))
  default = {}
}

variable "aca_jobs" {
  description = "Map of Manual Jobs to deploy"
  # Key = Job Name, Value = Config
  type = map(object({
    name            = string
    image_repo      = string
    cpu             = optional(number, 0.5)
    memory          = optional(string, "1Gi")
    replica_timeout = optional(number, 600)
    env_vars        = optional(map(string), {})
  }))
  default = {}
}

variable "tags" {
  type        = map(string)
  description = "Default tags for all resources (includes ManagedBy)"
}
variable "project_id" {
  type        = string
  description = "The specific project ID for the apps"
}
variable "costcenter" {
  type        = string
  description = "The cost center for billing"
}

# SAGA-specific billing tags (ESB project, separate from CoreBanking)
variable "saga_project_id" {
  type        = string
  description = "Project ID for SAGA / ESB demo resources"
  default     = "Project-ESB"
}
variable "saga_costcenter" {
  type        = string
  description = "Cost center for SAGA / ESB demo resources"
  default     = "Billing-ESB"
}
