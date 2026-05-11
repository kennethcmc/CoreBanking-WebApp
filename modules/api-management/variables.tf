variable "name" {
  description = "APIM instance name (must be globally unique)"
  type        = string
}

variable "location" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "publisher_name" {
  description = "Name of the organisation publishing the API"
  type        = string
}

variable "publisher_email" {
  description = "Contact email for the API publisher — Azure sends admin notifications here"
  type        = string
}

variable "sku_name" {
  description = "APIM SKU in the format <tier>_<capacity>. Use 'Consumption_0' for serverless dev/test or 'Developer_1' for VNet-capable staging."
  type        = string
  default     = "Consumption_0"
}

variable "subscription_required" {
  description = "Require callers to present an APIM subscription key (Ocp-Apim-Subscription-Key header). Always true for bank workloads."
  type        = bool
  default     = true
}

variable "allowed_caller_cidrs" {
  description = "List of CIDRs allowed to call the APIM gateway. Empty list = allow all (not recommended for banks). Uses APIM ip-filter policy."
  type        = list(string)
  default     = []
}

variable "azure_ad_tenant_id" {
  description = "Azure AD tenant ID for JWT validation. Set to enable OAuth 2.0 authentication (Level 3 security). Leave empty to skip JWT validation."
  type        = string
  default     = ""
}

variable "azure_ad_audience" {
  description = "App Registration client ID (audience) that callers must target when obtaining their Bearer token. Required when azure_ad_tenant_id is set."
  type        = string
  default     = ""
}

variable "service_bus_namespace" {
  description = "Hostname-only Service Bus namespace name (e.g. sb-esb-saga-dev, without .servicebus.windows.net)"
  type        = string
}

variable "queue_name" {
  description = "Service Bus queue the APIM policy will publish messages to"
  type        = string
}

variable "tags" {
  type    = map(string)
  default = {}
}
