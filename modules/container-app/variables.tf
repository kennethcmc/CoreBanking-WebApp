variable "name" { type = string }
variable "resource_group_name" { type = string }
variable "environment_id" { type = string }
variable "image" { type = string }
variable "target_port" { type = number }
variable "env_vars" {
  type    = map(string)
  default = {}
}
variable "registry_server" { type = string }
variable "cpu" { 
  description = "CPU cores allocated to the container (e.g., 0.25, 0.5, 1.0)"
  type        = number 
}

variable "memory" { 
  description = "Memory allocated to the container (e.g., '0.5Gi', '1Gi')"
  type        = string 
}
variable "identity_id" {
  description = "The ID of the User Assigned Identity for ACR Pull"
  type        = string
}
variable "tags" {
  description = "Tags to apply to resources"
  type        = map(string)
  default     = {}
}
variable "min_replicas" {
  type = number
}
variable "max_replicas" {
  type = number
}
variable "probe_initial_delay" {
  description = "Number of seconds to wait before running health probes"
  type        = number
  default     = 15
}
