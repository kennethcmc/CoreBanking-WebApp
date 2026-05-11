variable "namespace_name" {
  description = "Service Bus namespace name (globally unique, 6-50 chars, alphanumeric + hyphens)"
  type        = string
}

variable "location" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "sku" {
  description = "Service Bus SKU: Basic, Standard, or Premium"
  type        = string
  default     = "Standard"
}

variable "capacity" {
  description = "Messaging units (only used for Premium SKU): 1, 2, 4, 8, 16"
  type        = number
  default     = 1
}

variable "public_network_access_enabled" {
  description = "Allow public network access (set false for private endpoint only)"
  type        = bool
  default     = true
}

variable "local_auth_enabled" {
  description = "Allow SAS key auth (keep false for Entra-ID/managed identity only — more secure)"
  type        = bool
  default     = false
}

variable "queues" {
  description = "Map of queues to create within the namespace"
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

variable "tags" {
  type    = map(string)
  default = {}
}
