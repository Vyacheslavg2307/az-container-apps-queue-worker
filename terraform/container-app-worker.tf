# Worker Container App
# - Internal only (no public ingress)
# - Queue-based autoscaling (KEDA)
# - Scale-to-zero capable (min_replicas = 0)
# - Consumes jobs from Azure Storage Queue
resource "azurerm_container_app" "worker" {
  name                         = local.worker_app_name
  container_app_environment_id = azurerm_container_app_environment.main.id
  resource_group_name          = azurerm_resource_group.main.name
  revision_mode                = "Single"

  # Managed Identity for secure authentication
  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.worker.id]
  }

  # ACR image pull using Managed Identity (no credentials)
  registry {
    server   = azurerm_container_registry.acr.login_server
    identity = azurerm_user_assigned_identity.worker.id
  }

  ingress {
    external_enabled = false
    target_port      = local.worker_port
    transport        = "auto"

    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }

  # Container template
  template {
    # Worker Container
    container {
      name   = "worker"
      image  = local.worker_image_full
      cpu    = var.worker_cpu
      memory = var.worker_memory

      # Environment variables (non-sensitive)
      env {
        name  = "PORT"
        value = tostring(local.worker_port)
      }

      env {
        name  = "NODE_ENV"
        value = "production"
      }

      env {
        name  = "ENVIRONMENT"
        value = var.environment
      }

      env {
        name  = "AZURE_KEY_VAULT_URL"
        value = azurerm_key_vault.main.vault_uri
      }

      env {
        name  = "AZURE_STORAGE_QUEUE_NAME"
        value = local.jobs_queue_name
      }

      env {
        name  = "AZURE_CLIENT_ID"
        value = azurerm_user_assigned_identity.worker.client_id
      }

      # Storage connection string injected from Key Vault via Container Apps runtime
      env {
        name        = "AZURE_STORAGE_CONNECTION_STRING"
        secret_name = "storage-conn"
      }

      # Queue polling interval in milliseconds
      env {
        name  = "POLL_INTERVAL_MS"
        value = "5000"
      }
    }

    # Queue-based autoscaling (KEDA)
    min_replicas = var.worker_min_replicas
    max_replicas = var.worker_max_replicas

    # KEDA Azure Storage Queue scaler
    azure_queue_scale_rule {
      name         = "queue-rule"
      queue_name   = local.jobs_queue_name
      queue_length = var.queue_length_threshold

      authentication {
        secret_name       = "storage-conn"
        trigger_parameter = "connection"
      }
    }
  }

  # Secret fetched from Key Vault at runtime using the Worker's Managed Identity.
  # The Container App definition holds only the Key Vault reference.
  secret {
    name                = "storage-conn"
    key_vault_secret_id = azurerm_key_vault_secret.storage_connection_string.versionless_id
    identity            = azurerm_user_assigned_identity.worker.id
  }

  tags = local.common_tags

  depends_on = [
    azurerm_role_assignment.identity_rbac["worker_acr_pull"],
    azurerm_role_assignment.identity_rbac["worker_kv_secrets"],
    azurerm_role_assignment.identity_rbac["worker_queue_processor"],
    azurerm_role_assignment.identity_rbac["worker_queue_contributor"],
  ]
}
