###############################################################################
# Proxmox connection
###############################################################################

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

###############################################################################
# Placement and source template
###############################################################################

variable "node_name" {
  description = "Proxmox node to create the VM on."
  type        = string
}

variable "template_vm_id" {
  description = "VM ID of the existing Debian cloud-init template."
  type        = number
}

variable "template_node_name" {
  description = "Node holding the template, if different from node_name."
  type        = string
  default     = null
}

variable "clone_datastore_id" {
  description = "Datastore for the cloned disk. Null keeps the template's datastore."
  type        = string
  default     = null
}

variable "cloud_init_datastore_id" {
  description = "Datastore for the cloud-init drive (e.g. the one holding the template disks)."
  type        = string
}

###############################################################################
# VM identity and sizing
###############################################################################

variable "vm_id" {
  description = "Unique, currently UNUSED VM ID for the test VM. Must lie inside lab_vm_id_range."
  type        = number
}

variable "lab_vm_id_range" {
  description = "Inclusive VM ID block reserved for OpenTofu-managed lab VMs. Plans with a vm_id outside it are rejected."
  type = object({
    min = number
    max = number
  })
}

variable "pool_id" {
  description = "Optional existing resource pool for the VM (required for the pool-scoped token setup in the README)."
  type        = string
  default     = null
}

variable "vm_name" {
  description = "VM name and guest hostname (lowercase DNS label)."
  type        = string
}

variable "vm_description" {
  description = "Description shown in the Proxmox UI."
  type        = string
  default     = "BerlinITServices lab test VM. Managed by OpenTofu (environments/lab)."
}

variable "vm_tags" {
  description = "Additional tags. 'opentofu' (ownership) and 'lab' are always added."
  type        = list(string)
  default     = []
}

variable "cpu_cores" {
  description = "vCPU cores."
  type        = number
  default     = 2
}

variable "memory_mb" {
  description = "Memory in MiB."
  type        = number
  default     = 2048
}

variable "disk" {
  description = "Optional boot disk override (e.g. to grow the template disk). See modules/proxmox-vm/README.md before using."
  type = object({
    interface    = string
    datastore_id = string
    size_gb      = number
    discard      = optional(string, "ignore")
    iothread     = optional(bool, false)
    ssd          = optional(bool, false)
  })
  default = null
}

variable "agent_enabled" {
  description = "Enable QEMU guest agent integration. Only if qemu-guest-agent is installed and enabled in the template."
  type        = bool
  default     = false
}

###############################################################################
# Network and cloud-init
###############################################################################

variable "network_bridge" {
  description = "Existing bridge for the VM NIC."
  type        = string
}

variable "network_model" {
  description = "NIC model."
  type        = string
  default     = "virtio"
}

variable "network_vlan_id" {
  description = "Optional VLAN tag (bridge must be VLAN-aware)."
  type        = number
  default     = null
}

variable "ipv4_address" {
  description = "'dhcp' or static IPv4 in CIDR notation."
  type        = string
  default     = "dhcp"
}

variable "ipv4_gateway" {
  description = "IPv4 gateway for a static address; null with DHCP."
  type        = string
  default     = null
}

variable "dns_servers" {
  description = "DNS servers for the guest. Empty = Proxmox host defaults."
  type        = list(string)
  default     = []
}

variable "dns_domain" {
  description = "DNS search domain. Null = Proxmox host default."
  type        = string
  default     = null
}

variable "ci_user" {
  description = "Cloud-init user. Null = image default ('debian' on Debian cloud images)."
  type        = string
  default     = null
}

variable "ssh_public_keys" {
  description = "SSH public keys for the cloud-init user (public keys only, never private keys)."
  type        = list(string)
}
