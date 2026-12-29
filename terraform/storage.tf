# Storage Account for Azure Storage Queue
resource "azurerm_storage_account" "queue" {
  name                     = local.storage_account_name
  resource_group_name      = azurerm_resource_group.main.name
  location                 = azurerm_resource_group.main.location
  account_tier             = "Standard"
  account_replication_type = "LRS"
  account_kind             = "StorageV2"

  https_traffic_only_enabled = true
  min_tls_version            = "TLS1_2"

  tags = local.common_tags
}

# Queue for background job processing
# API sends messages → Worker consumes messages
resource "azurerm_storage_queue" "jobs" {
  name                 = local.jobs_queue_name
  storage_account_name = azurerm_storage_account.queue.name
}
