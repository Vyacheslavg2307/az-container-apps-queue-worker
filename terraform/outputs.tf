# Resource Group
output "resource_group_name" {
  description = "Name of the resource group"
  value       = azurerm_resource_group.main.name
}

# Container Registry
output "acr_login_server" {
  description = "ACR login server URL"
  value       = azurerm_container_registry.acr.login_server
}

output "acr_name" {
  description = "ACR name"
  value       = azurerm_container_registry.acr.name
}

# API URL
output "api_url" {
  description = "API application URL"
  value       = "https://${azurerm_container_app.api.ingress[0].fqdn}"
}

output "api_app_name" {
  description = "API Container App name"
  value       = azurerm_container_app.api.name
}

output "worker_app_name" {
  description = "Worker Container App name"
  value       = azurerm_container_app.worker.name
}

output "api_fqdn" {
  description = "API application FQDN"
  value       = azurerm_container_app.api.ingress[0].fqdn
}

# Container Apps Environment
output "container_apps_environment_name" {
  description = "Container Apps Environment name"
  value       = azurerm_container_app_environment.main.name
}

output "container_apps_environment_id" {
  description = "Container Apps Environment ID"
  value       = azurerm_container_app_environment.main.id
}

# Key Vault
output "key_vault_name" {
  description = "Key Vault name"
  value       = azurerm_key_vault.main.name
}

output "key_vault_uri" {
  description = "Key Vault URI"
  value       = azurerm_key_vault.main.vault_uri
}

# Managed Identities
output "api_identity_client_id" {
  description = "API Managed Identity client ID"
  value       = azurerm_user_assigned_identity.api.client_id
}

output "worker_identity_client_id" {
  description = "Worker Managed Identity client ID"
  value       = azurerm_user_assigned_identity.worker.client_id
}

output "api_identity_principal_id" {
  description = "API Managed Identity principal ID"
  value       = azurerm_user_assigned_identity.api.principal_id
}

output "worker_identity_principal_id" {
  description = "Worker Managed Identity principal ID"
  value       = azurerm_user_assigned_identity.worker.principal_id
}

# Log Analytics
output "log_analytics_workspace_name" {
  description = "Log Analytics Workspace name"
  value       = azurerm_log_analytics_workspace.main.name
}

output "log_analytics_workspace_id" {
  description = "Log Analytics Workspace ID"
  value       = azurerm_log_analytics_workspace.main.id
}

# Storage
output "storage_account_name" {
  description = "Storage Account name"
  value       = azurerm_storage_account.queue.name
}

output "queue_name" {
  description = "Storage Queue name"
  value       = azurerm_storage_queue.jobs.name
}

# DNS Zone
output "dns_zone_name_servers" {
  description = "Azure-assigned nameservers — set these as custom name servers at the domain registrar for dns_zone_name"
  value       = azurerm_dns_zone.main.name_servers
}

# Custom Domain
output "custom_domain_url" {
  description = "Custom domain URL for the API"
  value       = "https://${var.custom_domain_name}"
}

output "dns_cname_record" {
  description = "CNAME record created for the API custom domain (see dns.tf)"
  value = {
    name  = var.custom_domain_name
    type  = "CNAME"
    value = azurerm_dns_cname_record.api.record
    ttl   = azurerm_dns_cname_record.api.ttl
  }
}

# Worker internal URL
output "worker_internal_url" {
  description = "Worker's internal URL for service-to-service calls within the Container Apps environment"
  value       = "http://${local.worker_app_name}"
}

# Quick reference
output "deployment_info" {
  description = "Quick reference deployment information"
  value = {
    api_url          = "https://${azurerm_container_app.api.ingress[0].fqdn}"
    acr_login_server = azurerm_container_registry.acr.login_server
    key_vault_name   = azurerm_key_vault.main.name
    environment      = var.environment
    owner            = var.owner
  }
}
