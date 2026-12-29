variable "proxmox_endpoint" {
  description = "Proxmox VE API endpoint, e.g. https://pve.example.internal:8006/. The API token is read from PROXMOX_VE_API_TOKEN, never from variables."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^https://[A-Za-z0-9.-]+(:[0-9]+)?/?$", var.proxmox_endpoint))
    error_message = "proxmox_endpoint must be an https:// URL with host and optional port, e.g. https://pve.example.internal:8006/."
  }
}

variable "proxmox_insecure" {
  description = "Skip TLS certificate verification. Keep false. Only set true temporarily and knowingly (e.g. first bootstrap with the self-signed certificate)."
  type        = bool
  default     = false
  nullable    = false
}

variable "node_name" {
  description = "Proxmox node whose network interfaces are managed."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?$", var.node_name))
    error_message = "node_name must be a valid Proxmox node name (letters, digits, hyphens)."
  }
}
