output "internal_bridge" {
  description = "VLAN-aware internal bridge managed by OpenTofu."
  value = {
    name       = proxmox_network_linux_bridge.internal.name
    vlan_aware = proxmox_network_linux_bridge.internal.vlan_aware
    vids       = proxmox_network_linux_bridge.internal.vids
    ports      = proxmox_network_linux_bridge.internal.ports
  }
}

output "host_vlan_interfaces" {
  description = "Proxmox host VLAN interfaces: interface name and IPv4 address."
  value = {
    for key, iface in proxmox_network_linux_vlan.host : key => {
      name    = iface.name
      address = iface.address
    }
  }
}

output "opnsense_vm" {
  description = "OPNsense VM identity and attachments."
  value = {
    vm_id  = proxmox_virtual_environment_vm.opnsense.vm_id
    name   = proxmox_virtual_environment_vm.opnsense.name
    node   = proxmox_virtual_environment_vm.opnsense.node_name
    iso    = local.opnsense_iso
    wan    = "vmbr0"
    lan    = local.internal_bridge
    trunks = local.opnsense_trunks
    tags   = sort(proxmox_virtual_environment_vm.opnsense.tags)
  }
}
