resource "azurerm_private_dns_zone" "this" {
  name                = var.domain_name
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_private_dns_a_record" "root" {
  name                = "@" # Exact match for the root domain
  zone_name           = azurerm_private_dns_zone.this.name
  resource_group_name = var.resource_group_name
  ttl                 = 60
  records             = [var.initial_ip]
  tags                = var.tags

  # CRITICAL: This tells Terraform to deploy the initial IP, but then 
  # step back and let the ACI container manage it from then on.
  lifecycle {
    ignore_changes = [records]
  }
}

resource "azurerm_private_dns_zone_virtual_network_link" "vnet_link" {
  name                  = "link-to-vnet"
  resource_group_name   = var.resource_group_name
  private_dns_zone_name = azurerm_private_dns_zone.this.name
  virtual_network_id    = var.vnet_id
  tags                  = var.tags
}
