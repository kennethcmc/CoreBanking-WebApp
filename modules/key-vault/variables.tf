variable "name" {
  description = "Key Vault name (must be globally unique, 3-24 chars, alphanumeric + hyphens)"
  type        = string
}

variable "location" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "sku_name" {
  description = "SKU tier: standard or premium"
  type        = string
  default     = "standard"
}

variable "soft_delete_retention_days" {
  description = "Soft-delete retention period (7-90 days)"
  type        = number
  default     = 90
}

variable "public_network_access_enabled" {
  description = "Allow public network access (required when ADO-hosted agents need to read secrets). Tighten with IP rules."
  type        = bool
  default     = true
}

variable "network_acls_default_action" {
  description = "Default action when no network ACL rule matches: Allow or Deny"
  type        = string
  default     = "Allow"
}

variable "allowed_ip_rules" {
  description = "List of public IPs/CIDRs allowed to reach the vault (only applies when default_action is Deny)"
  type        = list(string)
  default     = []
}

variable "tags" {
  type    = map(string)
  default = {}
}
