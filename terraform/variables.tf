# ── Required ──────────────────────────────────────────────────────────────────

variable "environment" {
  type        = string
  description = "Environment name (e.g., dev, staging, prod)"
}

variable "owner" {
  type        = string
  description = "Owner or team responsible for the resources"
}

variable "location" {
  type        = string
  description = "Azure region for resource deployment (e.g., westeurope, eastus2)"
}

variable "resource_group_name" {
  type        = string
  description = "Name of the resource group"
}

variable "custom_domain_name" {
  type        = string
  description = "Custom domain for API ingress (e.g., api.example.com). Must be a subdomain of dns_zone_name."
}

variable "dns_zone_name" {
  type        = string
  description = "Root DNS zone to host in Azure DNS (e.g., example.com). custom_domain_name must be a subdomain of this zone."
}

variable "dns_zone_resource_group_name" {
  type        = string
  description = "Dedicated resource group for the DNS zone (kept separate from resource_group_name, prevent_destroy'd)."
}

variable "enable_managed_certificate" {
  type        = bool
  description = "Create the managed TLS certificate. Enable only after the hostname is registered with `az containerapp hostname add`."
  default     = false
}

# ── Container images ──────────────────────────────────────────────────────────

variable "api_image" {
  type        = string
  description = "Image tag for the API app in ACR (e.g., api:latest)"
}

variable "worker_image" {
  type        = string
  description = "Image tag for the Worker app in ACR (e.g., worker:latest)"
}

# ── API resources & scaling ───────────────────────────────────────────────────

variable "api_cpu" {
  type        = number
  description = "vCPU allocation for the API container (e.g., 0.25, 0.5, 1.0)"
}

variable "api_memory" {
  type        = string
  description = "Memory allocation for the API container (e.g., 0.5Gi, 1Gi)"
}

variable "api_min_replicas" {
  type        = number
  description = "Minimum API replicas — set to 0 for scale-to-zero"
}

variable "api_max_replicas" {
  type        = number
  description = "Maximum API replicas under load"
}

# ── Worker resources & scaling ────────────────────────────────────────────────

variable "worker_cpu" {
  type        = number
  description = "vCPU allocation for the Worker container (e.g., 0.25, 0.5, 1.0)"
}

variable "worker_memory" {
  type        = string
  description = "Memory allocation for the Worker container (e.g., 0.5Gi, 1Gi)"
}

variable "worker_min_replicas" {
  type        = number
  description = "Minimum Worker replicas — set to 0 for scale-to-zero"
}

variable "worker_max_replicas" {
  type        = number
  description = "Maximum Worker replicas under load"
}

variable "queue_length_threshold" {
  type        = number
  description = "Queue messages per replica that triggers Worker scale-out (KEDA)"
}

# ── Tags ──────────────────────────────────────────────────────────────────────

variable "tags" {
  type        = map(string)
  description = "Additional tags to apply to all resources"
  default     = {}
}
