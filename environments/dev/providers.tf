provider "azurerm" {
  features {}
  subscription_id = var.subscription_id

  # Use Azure AD (Managed Identity / Service Principal) for storage operations
  # instead of the default key-based auth. Required when shared_access_key_enabled
  # = false on any storage account managed by this configuration.
  storage_use_azuread = true
}

provider "azapi" {
  subscription_id = var.subscription_id
}

terraform {
  backend "azurerm" {}
}
