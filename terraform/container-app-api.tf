# API Container App
# - Publicly accessible via HTTPS ingress
# - HTTP-based autoscaling (KEDA)
# - Scale-to-zero capable (min_replicas = 0)
# - Managed Identity for ACR pull and Key Vault access
resource "azurerm_container_app" "api" {
  name                         = local.api_app_name
  container_app_environment_id = azurerm_container_app_environment.main.id
  resource_group_name          = azurerm_resource_group.main.name
  revision_mode                = "Single"

  # Managed Identity for secure authentication
  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.api.id]
  }

  # ACR image pull using Managed Identity
  registry {
    server   = azurerm_container_registry.acr.login_server
    identity = azurerm_user_assigned_identity.api.id
  }

  # Public ingress configuration
  ingress {
    external_enabled = true
    target_port      = local.api_port
    transport        = "auto"

    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }

  # Container template
  template {
    # API Container
    container {
      name   = "api"
      image  = local.api_image_full
      cpu    = var.api_cpu
      memory = var.api_memory

      # Environment variables
      env {
        name  = "PORT"
        value = tostring(local.api_port)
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
        value = azurerm_user_assigned_identity.api.client_id
      }

      # Storage connection string injected from Key Vault via Container Apps runtime
      env {
        name        = "AZURE_STORAGE_CONNECTION_STRING"
        secret_name = "storage-conn"
      }

      # Worker internal URL for service-to-service calls within the environment
      env {
        name  = "WORKER_URL"
        value = "http://${local.worker_app_name}"
      }

      # Liveness probe
      liveness_probe {
        transport = "HTTP"
        port      = local.api_port
        path      = "/health"

        initial_delay           = 5
        interval_seconds        = 30
        timeout                 = 5
        failure_count_threshold = 3
      }

      # Readiness probe
      readiness_probe {
        transport = "HTTP"
        port      = local.api_port
        path      = "/health"

        interval_seconds        = 10
        timeout                 = 5
        failure_count_threshold = 3
      }
    }

    # HTTP-based autoscaling (KEDA)
    min_replicas = var.api_min_replicas
    max_replicas = var.api_max_replicas

    http_scale_rule {
      name                = "http-rule"
      concurrent_requests = 100
    }
  }

  # Secret fetched from Key Vault at runtime using the API's Managed Identity.
  # The Container App definition holds only the Key Vault reference.
  secret {
    name                = "storage-conn"
    key_vault_secret_id = azurerm_key_vault_secret.storage_connection_string.versionless_id
    identity            = azurerm_user_assigned_identity.api.id
  }

  tags = local.common_tags

  depends_on = [
    azurerm_role_assignment.identity_rbac["api_acr_pull"],
    azurerm_role_assignment.identity_rbac["api_kv_secrets"],
    azurerm_role_assignment.identity_rbac["api_queue_sender"],
    azurerm_role_assignment.identity_rbac["api_queue_contributor"],
  ]
}
