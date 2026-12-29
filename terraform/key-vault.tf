# Azure Key Vault for application secrets
# Uses RBAC authorization (no access policies)
resource "azurerm_key_vault" "main" {
  name                = local.key_vault_name
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tenant_id           = data.azurerm_client_config.current.tenant_id
  sku_name            = "standard"

  # Use Azure RBAC for authorization (no legacy access policies)
  enable_rbac_authorization = true

  # Soft delete protection
  soft_delete_retention_days = 7
  purge_protection_enabled   = false # Set to true for production

  tags = local.common_tags
}

# Random password for example secrets
resource "random_password" "db_connection" {
  length  = 32
  special = true
}

resource "random_password" "api_key" {
  length  = 48
  special = false
}

# Example secret: Database Connection String
resource "azurerm_key_vault_secret" "db_connection_string" {
  name         = local.db_connection_string_secret_name
  value        = "Server=tcp:example-db.database.windows.net,1433;Database=appdb;User ID=appuser;Password=${random_password.db_connection.result};Encrypt=true;"
  key_vault_id = azurerm_key_vault.main.id

  depends_on = [
    azurerm_role_assignment.terraform_kv_admin
  ]

  tags = local.common_tags
}

# Example secret: External API Key
resource "azurerm_key_vault_secret" "external_api_key" {
  name         = local.external_api_key_secret_name
  value        = random_password.api_key.result
  key_vault_id = azurerm_key_vault.main.id

  depends_on = [
    azurerm_role_assignment.terraform_kv_admin
  ]

  tags = local.common_tags
}

# Store Storage Connection String in Key Vault for apps to retrieve.
# Secret values set here are also held in Terraform state.
resource "azurerm_key_vault_secret" "storage_connection_string" {
  name         = local.storage_connection_string_secret
  value        = azurerm_storage_account.queue.primary_connection_string
  key_vault_id = azurerm_key_vault.main.id

  depends_on = [
    azurerm_role_assignment.terraform_kv_admin
  ]

  tags = local.common_tags
}
