resource "azurerm_resource_group" "dns" {
  name     = var.dns_zone_resource_group_name
  location = var.location
  tags     = local.common_tags

  lifecycle {
    prevent_destroy = true
  }
}

resource "azurerm_dns_zone" "main" {
  name                = var.dns_zone_name
  resource_group_name = azurerm_resource_group.dns.name
  tags                = local.common_tags

  lifecycle {
    prevent_destroy = true
  }
}

# Relative record name under the zone, e.g. "api" from "api.example.com"
locals {
  dns_record_subdomain = trimsuffix(var.custom_domain_name, ".${var.dns_zone_name}")
}

resource "azurerm_dns_cname_record" "api" {
  name                = local.dns_record_subdomain
  zone_name           = azurerm_dns_zone.main.name
  resource_group_name = azurerm_resource_group.dns.name
  ttl                 = 3600
  record              = azurerm_container_app.api.ingress[0].fqdn

  tags = local.common_tags
}

# Domain-ownership proof Azure requires before it will register the hostname
# as a custom domain on the Container App (asuid.<hostname> TXT lookup).
resource "azurerm_dns_txt_record" "domain_verification" {
  name                = "asuid.${local.dns_record_subdomain}"
  zone_name           = azurerm_dns_zone.main.name
  resource_group_name = azurerm_resource_group.dns.name
  ttl                 = 3600

  record {
    value = azurerm_container_app.api.custom_domain_verification_id
  }

  tags = local.common_tags
}
