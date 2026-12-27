###############################################################################
# Placement and identity
###############################################################################

variable "node_name" {
  description = "Name of the Proxmox VE node the VM is created on."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?$", var.node_name))
    error_message = "node_name must be a valid Proxmox node name (letters, digits, hyphens)."
  }
}

variable "vm_id" {
  description = "Explicit, unique Proxmox VM ID for the new VM. Must not be used by any existing VM or template."
  type        = number
  nullable    = false

  validation {
    condition     = var.vm_id == floor(var.vm_id) && var.vm_id >= 100 && var.vm_id <= 999999999
    error_message = "vm_id must be an integer between 100 and 999999999 (Proxmox VE limits)."
  }
}

variable "allowed_vm_id_range" {
  description = "Inclusive range the vm_id must fall into. Use it to keep automation-managed VMs in a dedicated ID block, away from manually managed or production VMs."
  type = object({
    min = number
    max = number
  })
  default = {
    min = 100
    max = 999999999
  }
  nullable = false

  validation {
    condition     = var.allowed_vm_id_range.min >= 100 && var.allowed_vm_id_range.max <= 999999999 && var.allowed_vm_id_range.min <= var.allowed_vm_id_range.max
    error_message = "allowed_vm_id_range must satisfy 100 <= min <= max <= 999999999."
  }
}

variable "name" {
  description = "VM name. Must be a valid DNS label; cloud-init also uses it as the guest hostname."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$", var.name))
    error_message = "name must be a lowercase DNS label: a-z, 0-9 and '-', 1-63 characters, not starting or ending with '-'."
  }
}

variable "description" {
  description = "Free-text description shown in the Proxmox UI (Notes)."
  type        = string
  default     = "Managed by OpenTofu."
  nullable    = false
}

variable "tags" {
  description = "Additional Proxmox tags. The managed_tag is always added. Tags are sorted automatically to avoid perpetual diffs."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for t in var.tags : can(regex("^[a-z0-9_][a-z0-9_+.-]*$", t))])
    error_message = "Each tag must be lowercase and contain only a-z, 0-9, '_', '+', '.', '-'."
  }
}

variable "pool_id" {
  description = "Optional existing Proxmox resource pool to place the VM in. Enables pool-scoped (least-privilege) API tokens. The pool is not created by this module."
  type        = string
  default     = null
}

variable "managed_tag" {
  description = "Ownership tag added to every VM created by this module. The pre-plan safety check refuses to target an existing VM ID unless that VM carries this tag. Never add this tag manually to VMs that are not managed by OpenTofu."
  type        = string
  default     = "opentofu"
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9_][a-z0-9_+.-]*$", var.managed_tag))
    error_message = "managed_tag must be lowercase and contain only a-z, 0-9, '_', '+', '.', '-'."
  }
}

###############################################################################
# Source template / clone
###############################################################################

variable "template_vm_id" {
  description = "VM ID of the existing cloud-init enabled template to clone."
  type        = number
  nullable    = false

  validation {
    condition     = var.template_vm_id == floor(var.template_vm_id) && var.template_vm_id >= 100 && var.template_vm_id <= 999999999
    error_message = "template_vm_id must be an integer between 100 and 999999999."
  }
}

variable "template_node_name" {
  description = "Node that holds the template. Null means the template lives on node_name."
  type        = string
  default     = null
}

variable "full_clone" {
  description = "Create a full clone (independent copy). A linked clone (false) depends on the template's disks and requires storage that supports it."
  type        = bool
  default     = true
  nullable    = false
}

variable "clone_datastore_id" {
  description = "Target datastore for the cloned disks. Null keeps the template's datastore."
  type        = string
  default     = null
}

###############################################################################
# Compute
###############################################################################

variable "cpu_cores" {
  description = "Number of vCPU cores."
  type        = number
  default     = 2
  nullable    = false

  validation {
    condition     = var.cpu_cores == floor(var.cpu_cores) && var.cpu_cores >= 1 && var.cpu_cores <= 128
    error_message = "cpu_cores must be an integer between 1 and 128."
  }
}

variable "cpu_type" {
  description = "Emulated CPU type. x86-64-v2-AES is the Proxmox VE default for new VMs and supports live migration between most hosts. Use 'host' for maximum performance on a single node."
  type        = string
  default     = "x86-64-v2-AES"
  nullable    = false
}

variable "memory_mb" {
  description = "Dedicated memory in MiB."
  type        = number
  default     = 2048
  nullable    = false

  validation {
    condition     = var.memory_mb == floor(var.memory_mb) && var.memory_mb >= 512
    error_message = "memory_mb must be an integer of at least 512."
  }
}

###############################################################################
# Storage (optional override of the cloned boot disk)
###############################################################################

variable "disk" {
  description = <<-EOT
    Optional override for the cloned boot disk, typically to grow it. Null (default)
    keeps the template disk unchanged. When set, the provider manages ALL attributes
    of this disk: attributes not given here are reset to the provider defaults, so
    set discard/iothread/ssd to match the template. Disks can only grow, never shrink.
  EOT
  type = object({
    interface    = string
    datastore_id = string
    size_gb      = number
    discard      = optional(string, "ignore")
    iothread     = optional(bool, false)
    ssd          = optional(bool, false)
  })
  default = null

  validation {
    condition     = var.disk == null || can(regex("^(scsi|virtio|sata|ide)[0-9]+$", var.disk.interface))
    error_message = "disk.interface must look like scsi0, virtio0, sata0 or ide0."
  }

  validation {
    condition     = var.disk == null || try(var.disk.size_gb >= 1 && var.disk.size_gb == floor(var.disk.size_gb), false)
    error_message = "disk.size_gb must be a whole number of GiB, at least 1."
  }

  validation {
    condition     = var.disk == null || try(contains(["on", "ignore"], var.disk.discard), false)
    error_message = "disk.discard must be 'on' or 'ignore'."
  }
}

###############################################################################
# Network
###############################################################################

variable "network_bridge" {
  description = "Existing Proxmox bridge to attach the VM's first NIC to (e.g. vmbr0). The bridge is not created by this module."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-zA-Z][a-zA-Z0-9_.-]{0,14}$", var.network_bridge))
    error_message = "network_bridge must be a valid Linux interface name (max 15 characters)."
  }
}

variable "network_model" {
  description = "NIC model."
  type        = string
  default     = "virtio"
  nullable    = false

  validation {
    condition     = contains(["virtio", "e1000", "e1000e", "rtl8139", "vmxnet3"], var.network_model)
    error_message = "network_model must be one of: virtio, e1000, e1000e, rtl8139, vmxnet3."
  }
}

variable "network_vlan_id" {
  description = "Optional VLAN tag for the NIC. Null means untagged. The bridge must be VLAN-aware."
  type        = number
  default     = null

  validation {
    condition     = var.network_vlan_id == null || try(var.network_vlan_id >= 1 && var.network_vlan_id <= 4094, false)
    error_message = "network_vlan_id must be between 1 and 4094, or null."
  }
}

variable "network_firewall" {
  description = "Enable the Proxmox firewall on the NIC. Only effective if the firewall is enabled at datacenter/VM level."
  type        = bool
  default     = false
  nullable    = false
}

###############################################################################
# Cloud-init
###############################################################################

variable "cloud_init_datastore_id" {
  description = "Datastore for the cloud-init drive. Set explicitly: the provider defaults to 'local-lvm', which does not exist on every installation."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-zA-Z][a-zA-Z0-9_.-]*$", var.cloud_init_datastore_id))
    error_message = "cloud_init_datastore_id must be a valid Proxmox storage ID."
  }
}

variable "ipv4_address" {
  description = "IPv4 configuration for the first NIC: 'dhcp' or an address in CIDR notation (e.g. 192.0.2.10/24)."
  type        = string
  default     = "dhcp"
  nullable    = false

  validation {
    condition     = var.ipv4_address == "dhcp" || can(cidrhost(var.ipv4_address, 0))
    error_message = "ipv4_address must be 'dhcp' or an IPv4 address in CIDR notation, e.g. 192.0.2.10/24."
  }
}

variable "ipv4_gateway" {
  description = "IPv4 default gateway. Required for a static ipv4_address, must be null with DHCP."
  type        = string
  default     = null

  validation {
    condition     = var.ipv4_gateway == null || can(cidrhost("${coalesce(var.ipv4_gateway, "invalid")}/32", 0))
    error_message = "ipv4_gateway must be a plain IPv4 address (no prefix length) or null."
  }
}

variable "dns_servers" {
  description = "DNS servers passed via cloud-init. Empty list means the template/host defaults (Proxmox uses the host's resolv.conf)."
  type        = list(string)
  default     = []
  nullable    = false
}

variable "dns_domain" {
  description = "DNS search domain passed via cloud-init. Null means the host default."
  type        = string
  default     = null
}

variable "ci_user" {
  description = "Cloud-init user to create/configure. Null keeps the image default (Debian cloud images: 'debian')."
  type        = string
  default     = null

  validation {
    condition     = var.ci_user == null || can(regex("^[a-z_][a-z0-9_-]{0,31}$", coalesce(var.ci_user, "x")))
    error_message = "ci_user must be a valid Linux user name."
  }
}

variable "ssh_public_keys" {
  description = "SSH public keys injected for the cloud-init user. Password login is intentionally not supported by this module."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for k in var.ssh_public_keys : can(regex("^(ssh-(ed25519|rsa)|ecdsa-sha2-nistp(256|384|521)|sk-(ssh-ed25519|ecdsa-sha2-nistp256)@openssh\\.com) [A-Za-z0-9+/=]+( .*)?$", trimspace(k)))])
    error_message = "Each entry in ssh_public_keys must be an OpenSSH public key (ssh-ed25519 / ssh-rsa / ecdsa-sha2-* / sk-*)."
  }
}

###############################################################################
# Lifecycle / behaviour
###############################################################################

variable "started" {
  description = "Start the VM after creation."
  type        = bool
  default     = true
  nullable    = false
}

variable "start_on_boot" {
  description = "Start the VM automatically when the Proxmox node boots."
  type        = bool
  default     = false
  nullable    = false
}

variable "agent_enabled" {
  description = <<-EOT
    Enable the QEMU guest agent. Only set true if qemu-guest-agent is installed AND
    started in the template: otherwise the provider waits up to agent_timeout on
    every create/refresh. Required for the ipv4_addresses output.
  EOT
  type        = bool
  default     = false
  nullable    = false
}

variable "agent_timeout" {
  description = "How long to wait for the guest agent to report data."
  type        = string
  default     = "15m"
  nullable    = false
}

variable "protection" {
  description = "Set the Proxmox protection flag. While true, Proxmox itself refuses to delete the VM or its disks (also via OpenTofu)."
  type        = bool
  default     = false
  nullable    = false
}

variable "stop_on_destroy" {
  description = "Hard-stop instead of ACPI shutdown when the VM is destroyed. Recommended without guest agent, where ACPI shutdown may hang."
  type        = bool
  default     = true
  nullable    = false
}
