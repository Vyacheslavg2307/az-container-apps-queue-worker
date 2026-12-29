# Managed TLS certificate for the API custom domain. Azure only issues it once
# the hostname is registered on the Container App, so it is created in a second
# apply (see README, Custom domain).
resource "azurerm_container_app_environment_managed_certificate" "api" {
  count = var.enable_managed_certificate ? 1 : 0

  name                         = "cert-${replace(var.custom_domain_name, ".", "-")}"
  container_app_environment_id = azurerm_container_app_environment.main.id
  subject_name                 = var.custom_domain_name

  depends_on = [
    azurerm_dns_cname_record.api,
    azurerm_dns_txt_record.domain_verification,
  ]

  tags = local.common_tags
}

moved {
  from = azurerm_container_app_environment_managed_certificate.api
  to   = azurerm_container_app_environment_managed_certificate.api[0]
}
