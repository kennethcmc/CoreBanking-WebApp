resource "azurerm_servicebus_namespace" "this" {
  name                = var.namespace_name
  location            = var.location
  resource_group_name = var.resource_group_name
  sku                 = var.sku
  capacity            = var.sku == "Premium" ? var.capacity : 0

  minimum_tls_version           = "1.2"
  public_network_access_enabled = var.public_network_access_enabled
  local_auth_enabled            = var.local_auth_enabled

  tags = var.tags
}

resource "azurerm_servicebus_queue" "this" {
  for_each     = var.queues
  name         = each.value.name
  namespace_id = azurerm_servicebus_namespace.this.id

  max_size_in_megabytes                = try(each.value.max_size_mb, 1024)
  default_message_ttl                  = try(each.value.default_ttl, "P14D")
  max_delivery_count                   = try(each.value.max_delivery_count, 10)
  dead_lettering_on_message_expiration = try(each.value.dead_letter_on_expiration, true)
  lock_duration                        = try(each.value.lock_duration, "PT1M")
  requires_duplicate_detection         = try(each.value.duplicate_detection, false)
}
