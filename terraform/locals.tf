locals {
  # Common tags applied to all resources
  common_tags = merge(
    {
      Environment = var.environment
      Owner       = var.owner
      ManagedBy   = "Terraform"
      Project     = "ContainerApps"
    },
    var.tags
  )

  # Resource naming: Azure/naming/azurerm (module.naming in main.tf) — CAF
  # conventions, per-resource-type length/charset limits handled by the
  # module instead of hand-rolled substr()/replace() truncation.
  acr_name                = module.naming.container_registry.name_unique
  container_apps_env_name = module.naming.container_app_environment.name
  law_name                = module.naming.log_analytics_workspace.name
  storage_account_name    = module.naming.storage_account.name_unique
  key_vault_name          = module.naming.key_vault.name_unique

  # Per-workload identities and Container Apps need distinct names —
  # module.naming_api / module.naming_worker are separate module instances
  # (different suffix) rather than one shared instance, see main.tf.
  api_identity_name    = module.naming_api.user_assigned_identity.name
  worker_identity_name = module.naming_worker.user_assigned_identity.name
  api_app_name         = module.naming_api.container_app.name
  worker_app_name      = module.naming_worker.container_app.name

  # Queue name
  jobs_queue_name = "jobs"

  # Container listen ports — single source of truth for ingress target_port,
  # the PORT env var, and the API's liveness/readiness probes, so they can't
  # drift out of sync with each other.
  api_port    = 3000
  worker_port = 3001

  # Container image references
  api_image_full    = "${azurerm_container_registry.acr.login_server}/${var.api_image}"
  worker_image_full = "${azurerm_container_registry.acr.login_server}/${var.worker_image}"

  # Secret names in Key Vault
  db_connection_string_secret_name = "database-connection-string"
  external_api_key_secret_name     = "external-api-key"
  storage_connection_string_secret = "storage-connection-string"
}
