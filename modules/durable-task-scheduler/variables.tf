variable "name" {
  description = "DTS scheduler name"
  type        = string
}

variable "location" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "sku_name" {
  description = "DTS SKU name. GA offering is 'Dedicated'."
  type        = string
  default     = "Dedicated"
}

variable "sku_capacity" {
  description = "Capacity units for the DTS scheduler (Dedicated SKU)"
  type        = number
  default     = 1
}

variable "task_hub_name" {
  description = "Name of the Task Hub within the DTS scheduler"
  type        = string
}

variable "ip_allowlist" {
  description = "List of CIDR blocks allowed to reach the DTS scheduler (0.0.0.0/0 = allow all)"
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "tags" {
  type    = map(string)
  default = {}
}
