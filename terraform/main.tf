terraform {
  required_version = ">= 1.6"

  # Settings are supplied at init time: terraform init -backend-config=backend.hcl
  backend "azurerm" {}

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    random = {
      source  = "hashicorp/random"
      version = ">= 3.6"
    }
  }
}

locals {
  # ACR/Storage Account names are alphanumeric-only — the module doesn't
  # strip characters out of user-supplied suffix values, so var.owner
  # (e.g. "example-team") has to be pre-cleaned before it reaches any
  # module instance, not just the strict-charset resource types.
  naming_owner = lower(replace(var.owner, "/[^a-zA-Z0-9]/", ""))
}

module "naming" {
  source  = "Azure/naming/azurerm"
  version = "~> 0.4"
  suffix  = [var.environment, local.naming_owner]
}

module "naming_api" {
  source  = "Azure/naming/azurerm"
  version = "~> 0.4"
  suffix  = [var.environment, "api"]
}

module "naming_worker" {
  source  = "Azure/naming/azurerm"
  version = "~> 0.4"
  suffix  = [var.environment, "worker"]
}
