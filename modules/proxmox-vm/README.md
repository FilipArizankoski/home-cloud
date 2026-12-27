# Module: `proxmox-vm`

Creates **one** Proxmox VE virtual machine by **cloning an existing cloud-init
template**, configures CPU, memory, one NIC and cloud-init, and starts it.

The module never creates or changes nodes, bridges, storage, pools or templates.
It doesn't configure the provider either: the calling root module (for example
`environments/lab`) does that.

- Provider: [`bpg/proxmox`](https://search.opentofu.org/provider/bpg/proxmox/latest),
  resource `proxmox_virtual_environment_vm` (see `docs/decisions/0001-*`).
- OpenTofu `>= 1.10.0`, provider `>= 0.126.0, < 1.0.0` (the environment pins the exact minor version).

## Usage

```hcl
module "web01" {
  source = "../../modules/proxmox-vm"

  node_name           = "<node>"
  vm_id               = 9100
  allowed_vm_id_range = { min = 9100, max = 9199 }
  name                = "web01"
  template_vm_id      = 9000

  cpu_cores = 2
  memory_mb = 2048

  network_bridge          = "<bridge>"
  cloud_init_datastore_id = "<datastore>"
  ipv4_address            = "dhcp"
  ssh_public_keys         = [file("~/.ssh/id_ed25519.pub")]
}
```

## Safety checks (evaluated at plan time)

Before planning, the module reads every VM the API token can see
(`proxmox_virtual_environment_vms`). The plan fails if any of these is true:

| Check | Fails when |
|---|---|
| ID range | `vm_id` is outside `allowed_vm_id_range` |
| Ownership | `vm_id` is already used by a VM that doesn't carry `managed_tag` (default `opentofu`) |
| Template | `template_vm_id` doesn't exist, or isn't a template |
| Template node | the template isn't on `template_node_name` (default: `node_name`) |
| Self-clone | `vm_id == template_vm_id` |
| IP config | a static IP without a gateway, or DHCP with a gateway |

These checks run inside OpenTofu. They are only as complete as the token's
`VM.Audit` visibility, and they don't replace a review of the plan. Proxmox adds
its own protection: cloning onto a VM ID that already exists is refused by the API.

## Inputs

| Name | Type | Default | Notes |
|---|---|---|---|
| `node_name` | string | (required) | Target node |
| `vm_id` | number | (required) | Must be unused (or already owned by this module) |
| `allowed_vm_id_range` | object({min,max}) | 100–999999999 | Reserved ID block |
| `name` | string | (required) | Lowercase DNS label, also the guest hostname |
| `description` | string | `"Managed by OpenTofu."` | |
| `tags` | list(string) | `[]` | `managed_tag` is always added. Tags are sorted |
| `managed_tag` | string | `"opentofu"` | Ownership marker. Never add it to unmanaged VMs by hand |
| `pool_id` | string | `null` | Existing resource pool (needed for pool-scoped tokens) |
| `template_vm_id` | number | (required) | Source template |
| `template_node_name` | string | `null` | Set only if the template is on another node |
| `full_clone` | bool | `true` | Linked clones depend on the template |
| `clone_datastore_id` | string | `null` | Target datastore for the clone (null keeps the template's) |
| `cpu_cores` | number | `2` | |
| `cpu_type` | string | `"x86-64-v2-AES"` | |
| `memory_mb` | number | `2048` | Dedicated memory |
| `disk` | object | `null` | Optional boot-disk override (see below) |
| `network_bridge` | string | (required) | Existing bridge |
| `network_model` | string | `"virtio"` | |
| `network_vlan_id` | number | `null` | |
| `network_firewall` | bool | `false` | |
| `cloud_init_datastore_id` | string | (required) | The provider would otherwise default to `local-lvm` |
| `ipv4_address` | string | `"dhcp"` | `dhcp` or CIDR |
| `ipv4_gateway` | string | `null` | Required for a static IP |
| `dns_servers` | list(string) | `[]` | |
| `dns_domain` | string | `null` | |
| `ci_user` | string | `null` | Null keeps the image default user |
| `ssh_public_keys` | list(string) | `[]` | Public keys only. Password login isn't supported |
| `started` | bool | `true` | |
| `start_on_boot` | bool | `false` | |
| `agent_enabled` | bool | `false` | Only if the template runs `qemu-guest-agent` |
| `agent_timeout` | string | `"15m"` | |
| `protection` | bool | `false` | While true, Proxmox itself blocks deletion |
| `stop_on_destroy` | bool | `true` | Hard stop on destroy (no agent means ACPI may hang) |

## Outputs

`id`, `vm_id`, `name`, `node_name`, `tags`, `mac_addresses`, `ipv4_configured`,
`ipv4_addresses` (guest agent only, loopback removed), `primary_ipv4`.

## Disk override caveat

When `disk` is null, the cloned template disk is left exactly as it is.

When `disk` is set, the provider manages **every** attribute of that disk, and any
attribute you don't set is reset to the provider default. Make sure that:

- `interface` matches the template's boot disk (for example `scsi0`), or a new
  disk is added instead;
- `datastore_id` matches where the clone lives, or the disk is **moved**;
- `discard`, `iothread` and `ssd` match the template;
- `size_gb` only grows. Disks can't shrink.

## Changes that recreate the VM

Changing `vm_id`, the clone settings (`template_vm_id`, `template_node_name`,
`full_clone`, `clone_datastore_id`) or `node_name` can make the provider plan a
**replacement**: the existing VM and its disks are destroyed and a new one is
created. Always check the plan for `must be replaced` or `-/+`.

## Tests

The tests run offline against a mocked provider. They never contact Proxmox.

```bash
cd modules/proxmox-vm
tofu init
tofu test
```
