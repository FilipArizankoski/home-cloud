# Offline tests for the proxmox-vm module.
#
# Uses a MOCKED provider: no Proxmox API is contacted and nothing is created.
# All runs use `command = plan`. Run from modules/proxmox-vm:
#
#   tofu init && tofu test
#
# The mocked cluster contains:
#   - 9000: Debian template on node "pve1"
#   - 100 : production VM (no ownership tag)
#   - 9101: VM previously created by this module (tagged "opentofu")

mock_provider "proxmox" {
  mock_data "proxmox_virtual_environment_vms" {
    defaults = {
      vms = [
        { vm_id = 9000, name = "debian-tmpl", node_name = "pve1", template = true, status = "stopped", tags = ["template"] },
        { vm_id = 100, name = "prod-db", node_name = "pve1", template = false, status = "running", tags = ["prod"] },
        { vm_id = 9101, name = "lab-old", node_name = "pve1", template = false, status = "running", tags = ["lab", "opentofu"] },
      ]
    }
  }
}

variables {
  node_name               = "pve1"
  vm_id                   = 9100
  allowed_vm_id_range     = { min = 9100, max = 9199 }
  name                    = "lab-test-01"
  template_vm_id          = 9000
  network_bridge          = "vmbr0"
  cloud_init_datastore_id = "local-zfs"
  ssh_public_keys         = ["ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIExampleKeyOnlyForTests test@example"]
  tags                    = ["zeta", "lab"]
}

run "happy_path_free_id" {
  command = plan

  assert {
    condition     = proxmox_virtual_environment_vm.this.vm_id == 9100
    error_message = "vm_id not passed through."
  }

  assert {
    condition     = proxmox_virtual_environment_vm.this.tags == tolist(["lab", "opentofu", "zeta"])
    error_message = "Tags must be sorted, de-duplicated and include the ownership tag."
  }

  assert {
    condition     = proxmox_virtual_environment_vm.this.agent[0].enabled == false
    error_message = "Agent must be explicitly disabled by default."
  }

  assert {
    condition     = proxmox_virtual_environment_vm.this.clone[0].vm_id == 9000 && proxmox_virtual_environment_vm.this.clone[0].full == true
    error_message = "Must full-clone the template."
  }

  assert {
    condition     = proxmox_virtual_environment_vm.this.initialization[0].datastore_id == "local-zfs"
    error_message = "cloud-init datastore not passed through."
  }

  assert {
    condition     = length(proxmox_virtual_environment_vm.this.initialization[0].dns) == 0
    error_message = "No dns block expected when no DNS settings are given."
  }

  assert {
    condition     = length(proxmox_virtual_environment_vm.this.disk) == 0
    error_message = "Template disk must be left untouched when no disk override is given."
  }

  assert {
    condition     = proxmox_virtual_environment_vm.this.protection == false && proxmox_virtual_environment_vm.this.on_boot == false
    error_message = "Unexpected protection/on_boot defaults."
  }
}

run "rejects_id_of_unmanaged_existing_vm" {
  command = plan

  variables {
    vm_id               = 100
    allowed_vm_id_range = { min = 100, max = 9199 }
  }

  expect_failures = [proxmox_virtual_environment_vm.this]
}

run "accepts_id_of_vm_already_owned_by_opentofu" {
  command = plan

  variables {
    vm_id = 9101
  }

  assert {
    condition     = proxmox_virtual_environment_vm.this.vm_id == 9101
    error_message = "A VM carrying the ownership tag must be plannable (re-plan after create)."
  }
}

run "rejects_id_outside_allowed_range" {
  command = plan

  variables {
    vm_id = 9200
  }

  expect_failures = [proxmox_virtual_environment_vm.this]
}

run "rejects_non_template_source" {
  command = plan

  variables {
    template_vm_id = 100
  }

  expect_failures = [proxmox_virtual_environment_vm.this]
}

run "rejects_missing_template" {
  command = plan

  variables {
    template_vm_id = 8999
  }

  expect_failures = [proxmox_virtual_environment_vm.this]
}

run "rejects_template_on_other_node" {
  command = plan

  variables {
    node_name = "pve2"
  }

  expect_failures = [proxmox_virtual_environment_vm.this]
}

run "accepts_template_on_other_node_when_declared" {
  command = plan

  variables {
    node_name          = "pve2"
    template_node_name = "pve1"
  }

  assert {
    condition     = proxmox_virtual_environment_vm.this.clone[0].node_name == "pve1"
    error_message = "template_node_name must be passed to the clone block."
  }
}

run "rejects_id_equal_to_template" {
  command = plan

  variables {
    vm_id               = 9000
    allowed_vm_id_range = { min = 9000, max = 9199 }
  }

  expect_failures = [proxmox_virtual_environment_vm.this]
}

run "rejects_static_ip_without_gateway" {
  command = plan

  variables {
    ipv4_address = "192.0.2.10/24"
  }

  expect_failures = [proxmox_virtual_environment_vm.this]
}

run "static_ip_with_gateway_and_dns" {
  command = plan

  variables {
    ipv4_address = "192.0.2.10/24"
    ipv4_gateway = "192.0.2.1"
    dns_servers  = ["192.0.2.53"]
    dns_domain   = "lab.example"
  }

  assert {
    condition     = proxmox_virtual_environment_vm.this.initialization[0].ip_config[0].ipv4[0].gateway == "192.0.2.1"
    error_message = "Gateway not passed through."
  }

  assert {
    condition     = proxmox_virtual_environment_vm.this.initialization[0].dns[0].servers == tolist(["192.0.2.53"])
    error_message = "DNS servers not passed through."
  }

  assert {
    condition     = output.primary_ipv4 == "192.0.2.10"
    error_message = "primary_ipv4 must be the static address."
  }
}

run "rejects_invalid_inputs" {
  command = plan

  variables {
    name            = "Lab_Test"
    vm_id           = 50
    ssh_public_keys = ["not-a-key"]
    ipv4_address    = "10.0.0.5"
    tags            = ["Upper"]
  }

  expect_failures = [var.name, var.vm_id, var.ssh_public_keys, var.ipv4_address, var.tags]
}

run "rejects_unedited_placeholders" {
  command = plan

  variables {
    node_name               = "<PROXMOX_NODE_NAME>"
    network_bridge          = "<EXISTING_BRIDGE>"
    cloud_init_datastore_id = "<DATASTORE_ID>"
    template_vm_id          = 0
    allowed_vm_id_range     = { min = 0, max = 0 }
  }

  expect_failures = [var.node_name, var.network_bridge, var.cloud_init_datastore_id, var.template_vm_id, var.allowed_vm_id_range]
}

run "pool_passthrough" {
  command = plan

  variables {
    pool_id = "lab"
  }

  assert {
    condition     = proxmox_virtual_environment_vm.this.pool_id == "lab"
    error_message = "pool_id not passed through."
  }
}

run "disk_override" {
  command = plan

  variables {
    disk = { interface = "scsi0", datastore_id = "local-zfs", size_gb = 20, discard = "on", iothread = true, ssd = true }
  }

  assert {
    condition     = proxmox_virtual_environment_vm.this.disk[0].size == 20 && proxmox_virtual_environment_vm.this.disk[0].interface == "scsi0"
    error_message = "Disk override not applied."
  }
}
