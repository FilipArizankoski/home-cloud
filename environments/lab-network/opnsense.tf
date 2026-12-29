###############################################################################
# OPNsense firewall/router VM (VM ID 100)
#
# Created blank from the installer ISO. The OPNsense OS installation and its
# configuration (VLAN interfaces, gateways .1, DHCP/DNS, firewall rules) are
# still manual/future work.
#
# net0 = WAN toward the Fritz!Box on vmbr0 (untagged)
# net1 = LAN trunk on the internal VLAN-aware bridge vmbr1, carrying all
#        planned VLANs (10, 20, 30, 40, 50, 60). OPNsense creates the VLAN
#        interfaces on this trunk.
###############################################################################

locals {
  opnsense_vm_id  = 100
  opnsense_name   = "opnsense"
  opnsense_iso    = "local:iso/OPNsense-26.7-dvd-amd64.iso"
  opnsense_trunks = join(";", [for id in local.vlan_ids : tostring(id)])
}

resource "proxmox_virtual_environment_vm" "opnsense" {
  node_name     = var.node_name
  vm_id         = local.opnsense_vm_id
  name          = local.opnsense_name
  description   = "OPNsense firewall/router - VM managed by OpenTofu (environments/lab-network); OS installation/configuration is manual. See docs/architecture/network.md."
  tags          = ["opentofu", "opnsense"]
  on_boot       = true
  started       = false
  protection    = true
  scsi_hardware = "virtio-scsi-single"
  boot_order    = ["scsi0", "ide2", "net0"]

  cpu {
    cores   = 2
    sockets = 1
    type    = "x86-64-v2-AES"
  }

  memory {
    dedicated = 4096
  }

  operating_system {
    type = "l26"
  }

  # 40 GiB blank system disk. OPNsense is not a cloud-init image, so there is
  # no initialization/cloud-init drive.
  disk {
    interface    = "scsi0"
    datastore_id = "local"
    size         = 40
    file_format  = "qcow2"
    iothread     = true
  }

  cdrom {
    interface = "ide2"
    file_id   = local.opnsense_iso
  }

  # net0: WAN toward the Fritz!Box (untagged uplink bridge).
  network_device {
    bridge = "vmbr0"
    model  = "virtio"
  }

  # net1: LAN trunk on the internal VLAN bridge, passing all planned VLANs.
  network_device {
    bridge = local.internal_bridge
    model  = "virtio"
    queues = 2
    trunks = local.opnsense_trunks
  }
}
