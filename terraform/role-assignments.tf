# =============================================================================
# Terraform/Deployer RBAC
# =============================================================================

# Allow Terraform to manage Key Vault secrets
resource "azurerm_role_assignment" "terraform_kv_admin" {
  scope                = azurerm_key_vault.main.id
  role_definition_name = "Key Vault Administrator"
  principal_id         = data.azurerm_client_config.current.object_id
}

# =============================================================================
# API + Worker Managed Identity RBAC
# =============================================================================

locals {
  # Every (identity, resource, role) grant the two Container Apps identities
  # need. Both identities get the same ACR/Key Vault access; queue access is
  # split by direction (API sends, worker processes) plus a shared
  # Contributor grant both need for queue metadata (createIfNotExists()).
  identity_role_assignments = {
    api_acr_pull = {
      principal_id = azurerm_user_assigned_identity.api.principal_id
      scope        = azurerm_container_registry.acr.id
      role         = "AcrPull"
    }
    api_kv_secrets = {
      principal_id = azurerm_user_assigned_identity.api.principal_id
      scope        = azurerm_key_vault.main.id
      role         = "Key Vault Secrets User"
    }
    api_queue_sender = {
      principal_id = azurerm_user_assigned_identity.api.principal_id
      scope        = azurerm_storage_account.queue.id
      role         = "Storage Queue Data Message Sender"
    }
    api_queue_contributor = {
      principal_id = azurerm_user_assigned_identity.api.principal_id
      scope        = azurerm_storage_account.queue.id
      role         = "Storage Queue Data Contributor"
    }
    worker_acr_pull = {
      principal_id = azurerm_user_assigned_identity.worker.principal_id
      scope        = azurerm_container_registry.acr.id
      role         = "AcrPull"
    }
    worker_kv_secrets = {
      principal_id = azurerm_user_assigned_identity.worker.principal_id
      scope        = azurerm_key_vault.main.id
      role         = "Key Vault Secrets User"
    }
    worker_queue_processor = {
      principal_id = azurerm_user_assigned_identity.worker.principal_id
      scope        = azurerm_storage_account.queue.id
      role         = "Storage Queue Data Message Processor"
    }
    worker_queue_contributor = {
      principal_id = azurerm_user_assigned_identity.worker.principal_id
      scope        = azurerm_storage_account.queue.id
      role         = "Storage Queue Data Contributor"
    }
  }
}

resource "azurerm_role_assignment" "identity_rbac" {
  for_each = local.identity_role_assignments

  scope                = each.value.scope
  role_definition_name = each.value.role
  principal_id         = each.value.principal_id
}
