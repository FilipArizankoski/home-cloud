###############################################################################
# Safety lookup
#
# Lists every VM/template visible to the API token across the cluster. Used by
# the preconditions below to refuse plans that would target a VM ID that is
# already in use by something this module does not own, or clone from a source
# that is not a template. Effectiveness depends on the token having VM.Audit on
# all VMs (see README "API token").
###############################################################################

data "proxmox_virtual_environment_vms" "all" {}

locals {
  all_vms = data.proxmox_virtual_environment_vms.all.vms

  # VM currently occupying the requested ID, if any (IDs are cluster-unique).
  existing_vm = one([for v in local.all_vms : v if v.vm_id == var.vm_id])

  # The requested source template, if it exists.
  template_vm = one([for v in local.all_vms : v if v.vm_id == var.template_vm_id])

  template_node = coalesce(var.template_node_name, var.node_name)

  # Proxmox stores tags sorted; sorting here avoids a perpetual diff.
  tags = sort(distinct(concat([var.managed_tag], var.tags)))

  ipv4_is_static = var.ipv4_address != "dhcp"
}

###############################################################################
# Virtual machine
###############################################################################

resource "proxmox_virtual_environment_vm" "this" {
  node_name   = var.node_name
  vm_id       = var.vm_id
  name        = var.name
  description = var.description
  tags        = local.tags
  pool_id     = var.pool_id

  started         = var.started
  on_boot         = var.start_on_boot
  protection      = var.protection
  stop_on_destroy = var.stop_on_destroy

  clone {
    vm_id        = var.template_vm_id
    node_name    = var.template_node_name
    full         = var.full_clone
    datastore_id = var.clone_datastore_id
  }

  # Always explicit: a clone otherwise inherits the template's agent flag, and
  # an enabled-but-absent agent stalls the provider for agent_timeout.
  agent {
    enabled = var.agent_enabled
    timeout = var.agent_timeout
  }

  cpu {
    cores = var.cpu_cores
    type  = var.cpu_type
  }

  memory {
    dedicated = var.memory_mb
  }

  operating_system {
    type = "l26"
  }

  dynamic "disk" {
    for_each = var.disk == null ? [] : [var.disk]
    content {
      interface    = disk.value.interface
      datastore_id = disk.value.datastore_id
      size         = disk.value.size_gb
      discard      = disk.value.discard
      iothread     = disk.value.iothread
      ssd          = disk.value.ssd
    }
  }

  network_device {
    bridge   = var.network_bridge
    model    = var.network_model
    vlan_id  = var.network_vlan_id
    firewall = var.network_firewall
  }

  initialization {
    datastore_id = var.cloud_init_datastore_id

    ip_config {
      ipv4 {
        address = var.ipv4_address
        gateway = var.ipv4_gateway
      }
    }

    dynamic "dns" {
      for_each = length(var.dns_servers) > 0 || var.dns_domain != null ? [1] : []
      content {
        servers = length(var.dns_servers) > 0 ? var.dns_servers : null
        domain  = var.dns_domain
      }
    }

    dynamic "user_account" {
      for_each = var.ci_user != null || length(var.ssh_public_keys) > 0 ? [1] : []
      content {
        username = var.ci_user
        keys     = length(var.ssh_public_keys) > 0 ? [for k in var.ssh_public_keys : trimspace(k)] : null
      }
    }
  }

  lifecycle {
    precondition {
      condition     = var.vm_id >= var.allowed_vm_id_range.min && var.vm_id <= var.allowed_vm_id_range.max
      error_message = "SAFETY: vm_id ${var.vm_id} is outside the allowed range ${var.allowed_vm_id_range.min}-${var.allowed_vm_id_range.max}."
    }

    precondition {
      condition     = var.vm_id != var.template_vm_id
      error_message = "SAFETY: vm_id must differ from template_vm_id."
    }

    precondition {
      condition     = local.existing_vm == null || contains(try(coalesce(local.existing_vm.tags, []), []), var.managed_tag)
      error_message = "SAFETY: VM ID ${var.vm_id} is already used by '${try(local.existing_vm.name, "?")}' on node '${try(local.existing_vm.node_name, "?")}', which does not carry the '${var.managed_tag}' tag. Refusing to target a VM this configuration does not own. Choose an unused vm_id."
    }

    precondition {
      condition     = local.template_vm != null && try(local.template_vm.template, false)
      error_message = "SAFETY: template_vm_id ${var.template_vm_id} does not exist or is not a template (or the API token cannot see it)."
    }

    precondition {
      condition     = try(local.template_vm.node_name, "") == local.template_node
      error_message = "Template ${var.template_vm_id} is on node '${try(local.template_vm.node_name, "?")}', expected '${local.template_node}'. Set template_node_name if the template lives on another node."
    }

    precondition {
      condition     = local.ipv4_is_static == (var.ipv4_gateway != null)
      error_message = "ipv4_gateway must be set for a static ipv4_address and must be null when ipv4_address is 'dhcp'."
    }
  }
}
