variable "name" { type = string }
variable "location" { type = string }
variable "resource_group_name" { type = string }
variable "service_plan_id" { type = string }
variable "subnet_id" { type = string }

# Container settings
variable "docker_image_name" { type = string }
variable "docker_registry_url" { type = string }
variable "container_port" { type = number }

# App configuration
variable "app_settings" {
  type    = map(string)
  default = {}
}

# Hardening settings (Corrected to multi-line syntax)
variable "https_only" {
  type    = bool
  default = true
}

variable "minimum_tls_version" {
  type    = string
  default = "1.2"
}

variable "ftps_state" {
  type    = string
  default = "Disabled"
}

variable "always_on" {
  type    = bool
  default = true
}

variable "http2_enabled" {
  type    = bool
  default = true
}

variable "public_network_access_enabled" {
  description = "Enable public network access for the Web App."
  type        = bool
  default     = true
}

variable "allowed_ips" {
  description = "List of allowed Source IP CIDRs"
  type        = list(string)
  default     = []
}

variable "log_analytics_workspace_id" {
  description = "The ID of the Log Analytics Workspace to send diagnostic logs to."
  type        = string
}

variable "tags" {
  type    = map(string)
  default = {}
}
