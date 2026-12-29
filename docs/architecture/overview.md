# Architecture overview

The target network topology (Fritz!Box, OPNsense, and the management, services,
application, storage, LLM and bots VLANs) is documented in
[network.md](network.md).

## Current scope (Phase 1, milestone 1)

```
 Operator workstation                          Proxmox VE (existing)
 ┌──────────────────────────────┐   HTTPS/8006  ┌──────────────────────────────┐
 │ environments/lab             │  API token    │ node                         │
 │  ├─ providers.tf  (bpg)      │──────────────▶│  ├─ template (existing)      │
 │  ├─ main.tf ──▶ module       │  TLS verified │  │     │ full clone          │
 │  └─ terraform.tfstate (local)│               │  │     ▼                     │
 │                              │               │  ├─ lab VM (created)         │
 │ modules/proxmox-vm           │               │  ├─ bridge (existing)        │
 │  └─ VM resource + guards     │               │  └─ datastore (existing)     │
 └──────────────────────────────┘               └──────────────────────────────┘
```

- **Module (`modules/proxmox-vm`)** is a reusable unit that describes one VM. It
  has no provider configuration and no environment-specific values, and it
  contains the safety preconditions.
- **Environment (`environments/<env>`)** is a root module. It configures the
  provider, pins versions, holds the state, and turns environment variables into
  module inputs.
- **Network environment (`environments/lab-network`)** manages the internal
  VLAN-aware bridge `vmbr1`, the Proxmox host VLAN interfaces `vmbr1.10` /
  `vmbr1.40` and the OPNsense VM 100 (2 vCPU, 4 GB RAM, 40 GB disk; WAN on
  `vmbr0`, all VLANs on an `vmbr1` trunk) (see [network.md](network.md),
  [ADR 0004](../decisions/0004-proxmox-network-in-opentofu.md) and
  [ADR 0005](../decisions/0005-opnsense-vm-in-opentofu.md)).
- **Existing infrastructure** (nodes, the uplink bridge `vmbr0`, storage,
  templates, pools) is only read, never managed, except the internal VLAN
  bridge and host VLAN interfaces managed by `environments/lab-network`.

## Layering for later phases

| Phase | Layer | Interface to this repo |
|---|---|---|
| 1 | Proxmox automation (this repo) | Modules plus per-environment root modules |
| 2 | Ansible guest configuration | Reads `tofu output -json` (name, IP, MAC, tags), for example through a generated inventory. Tags such as `lab` become Ansible groups |
| 3 | Application deployment | Builds on the Ansible-managed hosts. No coupling to OpenTofu |
| 4 | Orchestration API | Runs OpenTofu non-interactively (plan → approval → apply) with generated variable files. It allocates VM IDs from `allowed_vm_id_range` blocks and owns the remote state |
| 5 | Customer portal | Talks only to the orchestration API, never to Proxmox or OpenTofu directly |

Design choices that keep this path open:

- Module inputs are plain, typed values (no provider objects, no
  environment lookups), so a machine can generate them.
- The module describes **one** VM. Fleets come from `for_each` over a map of VM
  specs in the root module, not from changes to the module.
- VM IDs are explicit inputs, and the module never picks one itself. ID
  allocation becomes an orchestration responsibility, limited by
  `allowed_vm_id_range`.
- Ownership is marked with a tag (`opentofu`) that both humans and the future
  API can check.
- Secrets reach the provider through environment variables, which maps directly
  onto a secrets manager later.
- Approval stays explicit: saved plans are the unit of review, for humans now
  and for API workflows later.

## Not decided yet (needs input)

- Remote state backend and encryption key management (see ADR 0002).
- Least-privilege token scope (ACL on `/` versus pool-scoped).
- IP address management (DHCP reservations versus static addresses from an IPAM).
  Target VLANs and subnets are listed in [network.md](network.md).
- How templates are built and versioned (out of scope here. Templates are expected to exist).
