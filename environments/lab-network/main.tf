###############################################################################
# BerlinITServices - lab Proxmox network
#
# Manages the internal VLAN-aware bridge and the Proxmox host's VLAN
# interfaces according to docs/architecture/network.md.
#
# Workload VMs attach to the internal bridge with modules/proxmox-vm and a
# network_vlan_id. The OPNsense VM (VM 100) is managed manually and is NOT
# imported into OpenTofu; its LAN NIC net1 is the trunk on this bridge.
#
# Workflow (never apply without reviewing a saved plan):
#   tofu plan -out=lab-network.tfplan
#   tofu show lab-network.tfplan
#   tofu apply lab-network.tfplan
###############################################################################

locals {
  internal_bridge = "vmbr1"
  vlan_ids        = [10, 20, 30, 40, 50, 60]

  # Proxmox host addressing: last usable address (.254) of the Management and
  # Storage VLANs. Gateways (.1) live on OPNsense. No gateway is configured on
  # these host interfaces, so the default route stays on vmbr0 for now.
  host_vlan_interfaces = {
    management = {
      name    = "vmbr1.10"
      address = "10.10.10.254/24"
      comment = "Proxmox host - Management VLAN 10 (gateway 10.10.10.1 on OPNsense)"
    }
    storage = {
      name    = "vmbr1.40"
      address = "10.10.40.254/24"
      comment = "Proxmox host - Storage VLAN 40 (gateway 10.10.40.1 on OPNsense)"
    }
  }
}

# vmbr1 existed before OpenTofu managed it. The import block puts it under
# management on the first plan/apply; afterwards the resource tracks it.
import {
  to = proxmox_network_linux_bridge.internal
  id = "${var.node_name}:${local.internal_bridge}"
}

resource "proxmox_network_linux_bridge" "internal" {
  node_name  = var.node_name
  name       = local.internal_bridge
  vlan_aware = true
  vids       = join(" ", [for id in local.vlan_ids : tostring(id)])
  ports      = []
  autostart  = true
  comment    = "Internal VLAN trunk bridge (OPNsense LAN + workload VLANs)"
}

# OPNsense creates the gateways (.1) for every VLAN; the Proxmox host itself
# gets an address only on Management (10) and Storage (40).
resource "proxmox_network_linux_vlan" "host" {
  for_each = local.host_vlan_interfaces

  node_name = var.node_name
  name      = each.value.name
  address   = each.value.address
  autostart = true
  comment   = each.value.comment
}
