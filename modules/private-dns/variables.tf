variable "resource_group_name" {
  description = "RG where the DNS Zone will be created"
  type        = string
}

variable "domain_name" {
  description = "The domain name (e.g., livelywave-xxx.azurecontainerapps.io)"
  type        = string
}

variable "dns_record_ip" {
  description = "The IP address for the wildcard record (Internal LB IP)"
  type        = string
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
