###############################################################################
# BerlinITServices - lab environment
#
# Provisions ONE test VM by cloning an existing Debian cloud-init template.
# It does not create or modify the Proxmox host, networks, storage or templates.
#
# Workflow (never apply without reviewing a saved plan):
#   tofu plan -out=lab.tfplan
#   tofu show lab.tfplan
#   tofu apply lab.tfplan
###############################################################################

module "test_vm" {
  source = "../../modules/proxmox-vm"

  node_name           = var.node_name
  vm_id               = var.vm_id
  allowed_vm_id_range = var.lab_vm_id_range
  name                = var.vm_name
  description         = var.vm_description
  tags                = concat(["lab"], var.vm_tags)
  pool_id             = var.pool_id

  template_vm_id     = var.template_vm_id
  template_node_name = var.template_node_name
  clone_datastore_id = var.clone_datastore_id
  full_clone         = true

  cpu_cores = var.cpu_cores
  memory_mb = var.memory_mb
  disk      = var.disk

  network_bridge  = var.network_bridge
  network_model   = var.network_model
  network_vlan_id = var.network_vlan_id

  cloud_init_datastore_id = var.cloud_init_datastore_id
  ipv4_address            = var.ipv4_address
  ipv4_gateway            = var.ipv4_gateway
  dns_servers             = var.dns_servers
  dns_domain              = var.dns_domain
  ci_user                 = var.ci_user
  ssh_public_keys         = var.ssh_public_keys

  agent_enabled = var.agent_enabled
  started       = true
  start_on_boot = false # test VM: do not auto-start with the node
  protection    = false # test VM: must remain destroyable
}
