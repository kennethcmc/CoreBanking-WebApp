variable "name" { type = string }
variable "location" { type = string }
variable "resource_group_name" { type = string }
variable "environment_id" { type = string }
variable "image" { type = string }
variable "registry_server" { type = string }
variable "identity_id" { type = string }

variable "cpu" { default = 0.5 }
variable "memory" { default = "1Gi" }

variable "trigger_type" {
  description = "Trigger type: 'Manual', 'Schedule', or 'Event'"
  type        = string
  default     = "Manual"
}

variable "replica_timeout" {
  description = "Timeout in seconds (default 30 mins)"
  type        = number
  default     = 1800
}

variable "replica_retry_limit" {
  description = "Number of retries on failure"
  type        = number
  default     = 0
}

variable "env_vars" {
  type    = map(string)
  default = {}
}

variable "tags" {
  type    = map(string)
  default = {}
}
