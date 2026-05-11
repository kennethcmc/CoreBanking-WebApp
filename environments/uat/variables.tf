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

variable "aci_apps" {
  description = "Map of ACI container groups to deploy (multi-port supported)"
  type = map(object({
    name           = string
    container_name = string
    image_repo     = string
    ports          = list(number)
    cpu            = number
    memory         = string
    env_vars       = optional(map(string), {})
    secure_env_vars = optional(map(string), {})
  }))
  default = {}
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
    name         = string
    image_repo   = string
    port         = number
    cpu          = number
    memory       = string
    min_replicas = number
    max_replicas = number
    env_vars     = map(string)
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
