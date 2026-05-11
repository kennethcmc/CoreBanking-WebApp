variable "name" {
  description = "Name of the Container Group"
  type        = string
}

variable "container_name" {
  description = "Name of the container within the group"
  type        = string
}

variable "location" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "subnet_id" {
  description = "ID of the delegated subnet (must be delegated to Microsoft.ContainerInstance/containerGroups)"
  type        = string
}

variable "identity_id" {
  description = "User Assigned Managed Identity ID for ACR pull"
  type        = string
}

variable "registry_server" {
  description = "Container registry login server (e.g., myacr.azurecr.io)"
  type        = string
}

variable "image" {
  description = "Full image reference including registry, repo, and tag"
  type        = string
}

variable "cpu" {
  type    = number
  default = 1.0
}

variable "memory" {
  type    = string
  default = "2.0"
}

variable "ports" {
  description = "List of TCP ports to expose from the container group"
  type        = list(number)
}

variable "env_vars" {
  description = "Plaintext environment variables"
  type        = map(string)
  default     = {}
}

variable "secure_env_vars" {
  description = "Secure environment variables (not shown in state output)"
  type        = map(string)
  default     = {}
  sensitive   = true
}

variable "restart_policy" {
  type    = string
  default = "Always"
}

variable "log_analytics_workspace_id" {
  description = "Log Analytics Workspace customer ID (GUID) — when set, container logs stream to this workspace"
  type        = string
  default     = ""
}

variable "log_analytics_workspace_key" {
  description = "Log Analytics Workspace primary shared key — paired with workspace_id"
  type        = string
  default     = ""
  sensitive   = true
}

variable "secret_volume" {
  description = "Map of filename => base64-encoded content. When non-empty, mounted as a read-only secret volume at secret_volume_mount_path (use for TLS certs/keys)."
  type        = map(string)
  default     = {}
  sensitive   = true
}

variable "secret_volume_mount_path" {
  description = "Mount path for the secret volume inside the container"
  type        = string
  default     = "/certs"
}

variable "tags" {
  type    = map(string)
  default = {}
}
