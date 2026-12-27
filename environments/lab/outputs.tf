output "vm_id" {
  description = "Proxmox VM ID of the test VM."
  value       = module.test_vm.vm_id
}

output "vm_name" {
  description = "Name / hostname of the test VM."
  value       = module.test_vm.name
}

output "node_name" {
  description = "Proxmox node hosting the test VM."
  value       = module.test_vm.node_name
}

output "tags" {
  description = "Tags applied to the test VM."
  value       = module.test_vm.tags
}

output "mac_addresses" {
  description = "MAC addresses of the test VM (useful for DHCP reservations)."
  value       = module.test_vm.mac_addresses
}

output "ipv4_configured" {
  description = "IPv4 configuration requested via cloud-init."
  value       = module.test_vm.ipv4_configured
}

output "ipv4_addresses" {
  description = "IPv4 addresses reported by the guest agent (empty without agent)."
  value       = module.test_vm.ipv4_addresses
}

output "ssh_command" {
  description = "Convenience SSH command, if an address is known."
  value = (
    module.test_vm.primary_ipv4 == null
    ? "IP unknown (DHCP without guest agent): look up the lease for the MAC address above."
    : "ssh ${coalesce(var.ci_user, "debian")}@${module.test_vm.primary_ipv4}"
  )
}
