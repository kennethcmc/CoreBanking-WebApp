variable "function_app_name" {
  description = "Function App name (globally unique)"
  type        = string
}

variable "function_delegated_subnet_id" {
  description = "The Resource ID of the delegated subnet for the Function App VNet integration"
  type        = string
}

variable "service_plan_name" {
  description = "App Service Plan name (FC1 Flex Consumption)"
  type        = string
}

variable "location" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "storage_account_id" {
  description = "Resource ID of the storage account used for Function App deployment + state"
  type        = string
}

variable "storage_account_name" {
  description = "Storage account NAME (used for MI-based AzureWebJobsStorage__accountName)"
  type        = string
}

variable "storage_account_primary_blob_endpoint" {
  description = "Primary blob endpoint (e.g. https://stcbsagadev001.blob.core.windows.net/)"
  type        = string
}

variable "storage_account_primary_queue_endpoint" {
  description = "Primary queue endpoint — required for AzureWebJobsStorage__queueServiceUri (MI auth)"
  type        = string
}

variable "storage_account_primary_table_endpoint" {
  description = "Primary table endpoint — required for AzureWebJobsStorage__tableServiceUri (MI auth)"
  type        = string
}

variable "deployment_container_name" {
  description = "Blob container name used by Flex Consumption for deployment packages"
  type        = string
  default     = "app-package"
}

variable "python_version" {
  description = "Python runtime version (3.10, 3.11, 3.12)"
  type        = string
  default     = "3.11"
}

variable "maximum_instance_count" {
  description = "Maximum number of concurrent instances (Flex Consumption scales 0..max)"
  type        = number
  default     = 40
}

variable "instance_memory_in_mb" {
  description = "Memory per instance (MB). Flex Consumption valid values: 512, 2048, 4096"
  type        = number
  default     = 2048
}

variable "app_settings" {
  description = "Function App application settings (environment variables)"
  type        = map(string)
  default     = {}
}

variable "app_insights_connection_string" {
  description = "Application Insights connection string for function telemetry"
  type        = string
  default     = ""
  sensitive   = true
}

variable "tags" {
  type    = map(string)
  default = {}
}
