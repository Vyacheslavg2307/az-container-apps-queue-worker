# Azure Container Registry
# Security: Admin account DISABLED - all access via Managed Identity + RBAC
resource "azurerm_container_registry" "acr" {
  name                = local.acr_name
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  sku                 = "Basic"

  # SECURITY: Admin account disabled - use Managed Identity for authentication
  admin_enabled = false

  tags = local.common_tags
}
