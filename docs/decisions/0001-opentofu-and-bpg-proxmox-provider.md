# ADR 0001: OpenTofu with the bpg/proxmox provider

- Status: Accepted
- Date: 2026-12-18

## Context

BerlinITServices needs declarative, reviewable automation for Proxmox VE. The
tooling must be open source and free of vendor lock-in (the platform is meant to
be sovereign), and later orchestration layers must be able to reuse it.

## Decision

1. **OpenTofu** (MPL-2.0, Linux Foundation) is the infrastructure-as-code engine.
   The minimum version is `>= 1.10.0`, and the configuration was validated with 1.13.9.
2. **`bpg/proxmox`** is the provider. It is the most actively maintained Proxmox VE
   provider, ships in the OpenTofu registry, and supports API-token authentication.
3. The resource is **`proxmox_virtual_environment_vm`**, chosen from the 0.126.0 schema and README:
   - `proxmox_virtual_environment_vm` is the mature core VM resource. It is not
     deprecated, and it still gets fixes and features.
   - `proxmox_vm` and `proxmox_virtual_environment_vm2` are marked by the
     provider as experimental and "MUST NOT be used in production".
   - `proxmox_cloned_vm` (opt-in management of clones) is newer and is the
     candidate to re-evaluate later. Migrating the VM resource to the Plugin
     Framework is a prerequisite for provider 1.0.
4. **Version pinning.** The environment uses `~> 0.126.0` (patch releases only),
   because a pre-1.0 provider may break compatibility in a minor release.
   `.terraform.lock.hcl` is committed to pin the checksums. The module declares a
   looser `>= 0.126.0, < 1.0.0`.

## Consequences

- Upgrading the provider is a deliberate step: read the CHANGELOG, bump the
  constraint, run `tofu init -upgrade`, then `tofu test` and `tofu plan`. Expect
  no changes.
- The provider's planned rename of resource types (ADR-007 upstream, the
  `proxmox_virtual_environment_*` → `proxmox_*` prefix) and the move of the VM
  resource to the Plugin Framework will need a `moved`/state migration at some point.
