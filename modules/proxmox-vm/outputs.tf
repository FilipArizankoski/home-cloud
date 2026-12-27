output "id" {
  description = "Provider resource ID of the VM."
  value       = proxmox_virtual_environment_vm.this.id
}

output "vm_id" {
  description = "Proxmox VM ID."
  value       = proxmox_virtual_environment_vm.this.vm_id
}

output "name" {
  description = "VM name."
  value       = proxmox_virtual_environment_vm.this.name
}

output "node_name" {
  description = "Proxmox node hosting the VM."
  value       = proxmox_virtual_environment_vm.this.node_name
}

output "tags" {
  description = "Tags applied to the VM."
  value       = proxmox_virtual_environment_vm.this.tags
}

output "mac_addresses" {
  description = "MAC addresses of the VM's network interfaces."
  value       = proxmox_virtual_environment_vm.this.mac_addresses
}

output "ipv4_configured" {
  description = "IPv4 configuration requested via cloud-init ('dhcp' or CIDR)."
  value       = var.ipv4_address
}

output "ipv4_addresses" {
  description = "Non-loopback IPv4 addresses reported by the QEMU guest agent. Empty when agent_enabled is false."
  value = [
    for ip in flatten(proxmox_virtual_environment_vm.this.ipv4_addresses) : ip
    if !startswith(ip, "127.")
  ]
}

output "primary_ipv4" {
  description = "Best-known IPv4 address: the static address if configured, otherwise the first agent-reported address, otherwise null."
  value = (
    var.ipv4_address != "dhcp"
    ? split("/", var.ipv4_address)[0]
    : try([for ip in flatten(proxmox_virtual_environment_vm.this.ipv4_addresses) : ip if !startswith(ip, "127.")][0], null)
  )
}
