variable "resource_group_name" {
  description = "RG where the DNS Zone will be created"
  type        = string
}

variable "domain_name" {
  description = "The exact domain name (e.g., tm-kafka-proxy-dev.generalbank.ca)"
  type        = string
}

variable "initial_ip" {
  description = "A placeholder IP address (e.g., 10.0.0.1) to create the record. The container will overwrite this."
  type        = string
  default     = "127.0.0.1"
}

variable "vnet_id" {
  description = "The ID of the Virtual Network to link"
  type        = string
}

variable "tags" {
  description = "Tags to apply to resources"
  type        = map(string)
  default     = {}
}
