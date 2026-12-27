# ADR 0003: Infrastructure safety guardrails

- Status: Accepted
- Date: 2026-12-18

## Context

The lab may share a Proxmox host with VMs that matter. A mistyped VM ID,
template ID or node name must not damage existing workloads. Automation must
never change infrastructure without a human reviewing it.

## Decision

Defense in depth, from cheapest to strongest:

1. **Input validation** (module variables): ID limits, DNS-safe names, valid
   CIDR, OpenSSH key format, interface names. The placeholders in
   `terraform.tfvars.example` are deliberately invalid, so an unedited copy fails at plan.
2. **Plan-time preconditions** (module, based on a cluster-wide VM listing):
   - `vm_id` must be in the configured `allowed_vm_id_range`.
   - `vm_id` must not be used by a VM without the ownership tag `opentofu`.
   - The source must exist, be a template, and be on the expected node.
   - `vm_id` must differ from `template_vm_id`.
3. **Proxmox's own checks**: a clone onto an existing VM ID is refused.
4. **Least-privilege API token** (README, "API token"): a dedicated role with no
   `Sys.Modify`, no `Permissions.Modify` and no storage or network administration.
   The recommended next step is a **pool-scoped** token, which makes it impossible
   for Proxmox to modify VMs outside the lab pool.
5. **Human gate**: no script or CI runs `apply` or `destroy`, and
   `-auto-approve` is never used. The workflow is always:
   `tofu plan -out=<file>` → `tofu show <file>` → review → `tofu apply <file>`.
   Applying a saved plan runs exactly what was reviewed.
6. **Destroy safety**: the lab VM uses `protection = false` so the test VM can be
   removed. Long-lived VMs should set `protection = true`, which makes Proxmox
   refuse deletion until it is cleared explicitly.

`lifecycle { prevent_destroy = true }` was **not** used. It can't be set by a
variable, so it would make the lab test VM impossible to destroy. Proxmox
`protection` gives the same safety per VM and can be configured.

## Operations that need extra care

| Operation | Risk |
|---|---|
| `tofu destroy` / `tofu apply` of a destroy plan | Deletes the VM **and its disks**. Irreversible |
| A plan showing `must be replaced` or `-/+` | The existing VM is destroyed and recreated, and its data is lost |
| Changing `vm_id`, `node_name`, clone settings | May force replacement |
| `tofu import` | Puts an existing VM under management, so later applies or destroys affect it. Never import production VMs into the lab |
| `tofu state rm`, or deleting the state file | Orphans the VM. A later apply tries to create it again |
| `-target`, `-replace`, `-auto-approve` | Bypass normal review. Don't use them without a written reason |
| Adding the `opentofu` tag to a VM by hand | Turns off the ownership check for that VM ID |
