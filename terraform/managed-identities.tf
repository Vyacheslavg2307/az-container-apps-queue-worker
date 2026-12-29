# User-Assigned Managed Identity for API Application
resource "azurerm_user_assigned_identity" "api" {
  name                = local.api_identity_name
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name

  tags = local.common_tags
}

# User-Assigned Managed Identity for Worker Application
resource "azurerm_user_assigned_identity" "worker" {
  name                = local.worker_identity_name
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name

  tags = local.common_tags
}
