# BerlinITServices: Proxmox infrastructure automation

Infrastructure as code for **BerlinITServices**, a European sovereign IT
infrastructure platform. This repository holds the OpenTofu automation for
Proxmox VE. It is the foundation for the later phases (Ansible guest
configuration, application deployment, orchestration API, customer portal).

> **Current milestone:** clone **one** test VM from an existing Debian cloud-init
> template on an existing Proxmox VE node. Nothing else is created or changed.
> **Nothing has been deployed yet.** The first `apply` is a manual, reviewed step.

---

## Contents

1. [Architecture](#architecture)
2. [Repository layout](#repository-layout)
3. [Prerequisites](#prerequisites)
4. [Proxmox API token](#proxmox-api-token)
5. [Template requirements](#template-requirements)
6. [Provider configuration and TLS](#provider-configuration-and-tls)
7. [Configure the lab](#configure-the-lab)
8. [Initialize, plan, deploy](#initialize-plan-deploy)
9. [Destroy the test VM](#destroy-the-test-vm)
10. [State](#state)
11. [Safety rules](#safety-rules)
12. [Testing and validation](#testing-and-validation)
13. [Troubleshooting](#troubleshooting)
14. [Assumptions that need your input](#assumptions-that-need-your-input)

---

## Architecture

- **`modules/proxmox-vm`** is a reusable module that describes one VM: it clones a
  template and sets CPU, RAM, NIC and cloud-init. It contains plan-time safety
  checks and no provider or environment configuration.
- **`environments/lab`** is the root module for the lab. It configures the
  provider, pins versions, keeps the (local) state, and calls the module once.
- **`environments/lab-network`** is the root module for the lab's Proxmox
  network: it manages the VLAN-aware internal bridge `vmbr1`, the Proxmox host
  VLAN interfaces `vmbr1.10` / `vmbr1.40`, and the OPNsense VM 100 (see
  [docs/architecture/network.md](docs/architecture/network.md) and
  [ADR 0004](docs/decisions/0004-proxmox-network-in-opentofu.md),
  [ADR 0005](docs/decisions/0005-opnsense-vm-in-opentofu.md)).
- **Provider:** [`bpg/proxmox`](https://search.opentofu.org/provider/bpg/proxmox/latest)
  `~> 0.126.0`, resource `proxmox_virtual_environment_vm`.
- **Engine:** OpenTofu `>= 1.10.0` (validated with 1.13.9).

More detail: [docs/architecture/overview.md](docs/architecture/overview.md) and the
target network topology in [docs/architecture/network.md](docs/architecture/network.md),
plus the decision records in [docs/decisions/](docs/decisions/).

## Repository layout

```
.
├── README.md
├── .gitignore
├── docs/
│   ├── architecture/overview.md
│   ├── architecture/network.md
│   └── decisions/
│       ├── 0001-opentofu-and-bpg-proxmox-provider.md
│       ├── 0002-local-state-for-lab.md
│       ├── 0003-infrastructure-safety-guardrails.md
│       ├── 0004-proxmox-network-in-opentofu.md
│       └── 0005-opnsense-vm-in-opentofu.md
├── environments/
│   ├── lab/
│   │   ├── versions.tf                # OpenTofu + provider version pins
│   │   ├── providers.tf               # endpoint/TLS; token from env var
│   │   ├── variables.tf
│   │   ├── main.tf                    # calls modules/proxmox-vm
│   │   ├── outputs.tf
│   │   ├── terraform.tfvars.example   # copy to terraform.tfvars (git-ignored)
│   │   └── .terraform.lock.hcl        # provider checksums (commit this)
│   └── lab-network/
│       ├── versions.tf / providers.tf / variables.tf
│       ├── main.tf                    # VLAN-aware vmbr1 + host VLAN interfaces
│       ├── opnsense.tf                # OPNsense VM 100 (ISO install, VLAN trunk)
│       ├── outputs.tf
│       ├── terraform.tfvars.example
│       └── .terraform.lock.hcl
└── modules/
    └── proxmox-vm/
        ├── versions.tf
        ├── variables.tf
        ├── main.tf
        ├── outputs.tf
        ├── README.md
        └── tests/safety.tftest.hcl    # offline tests (mocked provider)
```

## Prerequisites

| Item | Requirement |
|---|---|
| OpenTofu | `>= 1.10.0` ([install](https://opentofu.org/docs/intro/install/)) |
| Network | HTTPS access from the workstation to the Proxmox API (`:8006`). Registry access for `tofu init` |
| Proxmox VE | Existing node, bridge, datastore and Debian cloud-init **template** |
| API token | Dedicated user and token with a limited role (next section) |
| SSH key | An SSH key pair on the workstation. Only the **public** key goes into the config |
| VM ID | An **unused** VM ID inside a reserved ID block |

No SSH access from OpenTofu to the Proxmox host is needed. Everything this
configuration does goes through the API.

## Proxmox API token

Use a dedicated user and a privilege-separated token. **Never** use `root@pam`
or the `Administrator` role for automation.

Run these on a Proxmox node as root. Read each command before running it. This
setup isn't automated on purpose.

### Privileges needed

| Privilege | Why |
|---|---|
| `VM.Allocate` | Create the new VM |
| `VM.Clone` | Clone the template |
| `VM.Audit` | Read VM configuration and list VMs (the safety checks depend on it) |
| `VM.Config.CPU`, `VM.Config.Memory`, `VM.Config.Network`, `VM.Config.Disk`, `VM.Config.CDROM`, `VM.Config.Cloudinit`, `VM.Config.Options`, `VM.Config.HWType` | Configure the clone and its cloud-init drive |
| `VM.PowerMgmt` | Start and stop the VM |
| `VM.GuestAgent.Audit` (PVE 9) / `VM.Monitor` (PVE 8) | Read guest-agent data (IP addresses) |
| `Datastore.AllocateSpace`, `Datastore.Audit` | Allocate the disk and cloud-init drive |
| `SDN.Use` | Attach the NIC to the bridge (`/sdn/zones/localnetwork/<bridge>`) |
| `Sys.Audit` | Read node status |
| `Pool.Audit` | Read pool membership (pool-scoped setup) |
| `Sys.Modify` (only through `OpenTofuNetwork` on `/nodes/<NODE>`) | Manage the node's bridges/VLAN interfaces (`environments/lab-network`) |

The `OpenTofuLab` role leaves out `Sys.Modify`, `Permissions.Modify`,
`Datastore.Allocate`, `SDN.Allocate`, `User.Modify` and `Realm.*`. The token
can't change the host, storage, networks or users. For `environments/lab-network`
only, a separate `OpenTofuNetwork` role grants `Sys.Modify` scoped to
`/nodes/<NODE>` (not on `/`). This list comes from the Proxmox privilege
documentation and the provider documentation. It **hasn't yet been tested
against your cluster**: if an operation fails with `403 Permission check failed`,
the error names the missing privilege and path.

### Setup A: simple (ACL on `/`), for the first lab test

```bash
# PVE 9.x (on PVE 8.x replace VM.GuestAgent.Audit with VM.Monitor)
pveum role add OpenTofuLab -privs "VM.Allocate VM.Clone VM.Audit VM.PowerMgmt \
  VM.Config.CPU VM.Config.Memory VM.Config.Network VM.Config.Disk VM.Config.CDROM \
  VM.Config.Cloudinit VM.Config.Options VM.Config.HWType VM.GuestAgent.Audit \
  Datastore.AllocateSpace Datastore.Audit SDN.Use Sys.Audit Pool.Audit"

pveum user add opentofu@pve --comment "OpenTofu automation (BerlinITServices)"
pveum acl modify / --users opentofu@pve --roles OpenTofuLab

# privsep=1: the token has only the ACLs granted to the token itself
# (the effective rights are the intersection of the user's and the token's ACLs)
pveum user token add opentofu@pve lab --privsep 1 --comment "environments/lab"
pveum acl modify / --tokens 'opentofu@pve!lab' --roles OpenTofuLab

# Network environment (environments/lab-network): Sys.Modify scoped to the node
pveum role add OpenTofuNetwork -privs "Sys.Modify"
pveum acl modify /nodes/<NODE> --users opentofu@pve --roles OpenTofuNetwork
pveum acl modify /nodes/<NODE> --tokens 'opentofu@pve!lab' --roles OpenTofuNetwork
```

`token add` prints the secret **once**. Store it in a password manager.

> With an ACL on `/`, the token can modify **any** VM through the API. The
> "don't touch existing VMs" protection is then enforced by OpenTofu (safety
> checks and plan review), not by Proxmox.

### Setup B: pool-scoped (recommended once Setup A works)

With this setup, Proxmox itself makes it impossible to change VMs outside the
lab pool:

```bash
pveum pool add opentofu-lab --comment "OpenTofu-managed lab VMs"
pveum acl modify /pool/opentofu-lab                --tokens 'opentofu@pve!lab' --roles OpenTofuLab
pveum acl modify /vms/<TEMPLATE_VM_ID>             --tokens 'opentofu@pve!lab' --roles PVETemplateUser
pveum acl modify /storage/<DATASTORE_ID>           --tokens 'opentofu@pve!lab' --roles PVEDatastoreUser
pveum acl modify /sdn/zones/localnetwork/<BRIDGE>  --tokens 'opentofu@pve!lab' --roles PVESDNUser
pveum acl modify /nodes/<NODE>                     --tokens 'opentofu@pve!lab' --roles PVEAuditor
# grant the same ACLs to the user (--users opentofu@pve), then remove the ACLs on '/'

# Network environment: Sys.Modify on the node only, not on '/'
pveum role add OpenTofuNetwork -privs "Sys.Modify"
pveum acl modify /nodes/<NODE>        --users opentofu@pve --roles OpenTofuNetwork
pveum acl modify /nodes/<NODE>        --tokens 'opentofu@pve!lab' --roles OpenTofuNetwork
```

Then set `pool_id = "opentofu-lab"` in `terraform.tfvars`. With this setup the
token only sees the pool's VMs and the template, so the cluster-wide ID check
covers only what the token can see. Proxmox still refuses to clone onto an
existing ID.

## Template requirements

The template must already exist. This repository doesn't build templates. Check it with:

```bash
qm config <TEMPLATE_VM_ID>
```

| Requirement | Check in `qm config` |
|---|---|
| Is a template | `template: 1` |
| Debian cloud image (12 or 13 `genericcloud`/`generic` amd64) with cloud-init | Boot disk, for example `scsi0: <datastore>:base-<id>-disk-0,...` |
| Boots from that disk | `boot: order=scsi0` (or matching interface) |
| Linux OS type | `ostype: l26` |
| cloud-init drive (recommended) | `ide2: <datastore>:...cloudinit...`. If missing, the provider creates one on `cloud_init_datastore_id` |
| No ownership tag | `tags:` must **not** contain `opentofu` |
| Guest agent (optional) | If `qemu-guest-agent` is installed and enabled in the image, set `agent_enabled = true`. Otherwise leave it `false` |
| Serial console (recommended) | `serial0: socket` and `vga: serial0`, so the console works with cloud images |

Also note the template's boot disk **interface, datastore and size**. You need
them if you set the `disk` override (for example to grow the disk).

## Provider configuration and TLS

Configured in [environments/lab/providers.tf](environments/lab/providers.tf):

- `endpoint` comes from `proxmox_endpoint` (for example `https://pve.example.internal:8006/`).
- **Authentication:** only through the environment variable
  `PROXMOX_VE_API_TOKEN='opentofu@pve!lab=<secret>'`. No credentials live in
  `.tf` or `.tfvars` files. The provider doesn't write credentials to state.
- **TLS:** verification is **on** (`proxmox_insecure = false`). The provider requires TLS 1.3 by default.

Proxmox ships a self-signed certificate. Trust it properly instead of turning
off verification:

1. Best option: give Proxmox a publicly trusted certificate (built-in ACME,
   Datacenter → ACME) and use the matching hostname as the endpoint.
2. Otherwise, trust the cluster CA on the workstation:
   ```bash
   scp root@<PROXMOX_HOST>:/etc/pve/pve-root-ca.pem /tmp/pve-root-ca.pem
   sudo cp /tmp/pve-root-ca.pem /usr/local/share/ca-certificates/proxmox-root-ca.crt
   sudo update-ca-certificates
   ```
   The endpoint hostname or IP must appear in the node certificate's SAN.

`proxmox_insecure = true` turns off certificate checks. Anyone on the network
path could then capture the API token. Use it only knowingly and briefly.

## Configure the lab

```bash
cd environments/lab
cp terraform.tfvars.example terraform.tfvars   # git-ignored
$EDITOR terraform.tfvars
```

Replace **every** `<PLACEHOLDER>` and every `0`. The placeholders are
deliberately invalid: an unedited file fails validation with clear errors.

Find free IDs and existing names before choosing a VM ID:

```bash
# on a Proxmox node
pvesh get /cluster/resources --type vm --output-format text
pvesm status          # datastore IDs
ip -br link show type bridge   # bridges
```

## Initialize, plan, deploy

```bash
cd environments/lab

# 1. Credentials (current shell only; the leading space keeps it out of
#    bash history if HISTCONTROL includes ignorespace)
 export PROXMOX_VE_API_TOKEN='opentofu@pve!lab=<secret>'

# 2. Initialize (downloads the provider, checks it against .terraform.lock.hcl)
tofu init

# 3. Static checks (no API access)
tofu fmt -check -recursive ../..
tofu validate

# 4. Plan (READ-ONLY: queries the API, changes nothing) and save it
tofu plan -out=lab.tfplan

# 5. Review the saved plan
tofu show lab.tfplan
```

**Review checklist.** Only continue if all of these hold:

- [ ] `Plan: 1 to add, 0 to change, 0 to destroy.`
- [ ] The only resource is `module.test_vm.proxmox_virtual_environment_vm.this`
- [ ] `vm_id`, `node_name`, `name` and `clone.vm_id` are exactly as intended
- [ ] No `destroy`, `must be replaced` or `-/+` anywhere

```bash
# 6. Deploy: applies EXACTLY the reviewed plan (asks for nothing else)
tofu apply lab.tfplan

# 7. Inspect
tofu output
tofu plan          # must report: No changes.
rm lab.tfplan      # plan files may contain sensitive values
```

Expect the clone and first boot to take a few minutes. If the second
`tofu plan` shows changes, don't apply them. See
[Troubleshooting](#troubleshooting).

## Destroy the test VM

> **Destructive and irreversible.** The VM and **all its disks** are deleted, and
> the VM is removed from backup jobs.

```bash
cd environments/lab
tofu plan -destroy -out=destroy.tfplan
tofu show destroy.tfplan
#   Verify: "Plan: 0 to add, 0 to change, 1 to destroy."
#   and that the single resource is module.test_vm... with the expected vm_id.
tofu apply destroy.tfplan
rm destroy.tfplan
```

Never use `tofu destroy -auto-approve`. If a VM has `protection = true`,
Proxmox refuses deletion until protection is turned off with a separate,
reviewed apply.

## Lab network (VLAN bridge and host VLAN interfaces)

`environments/lab-network` manages the internal VLAN-aware bridge `vmbr1`, the
Proxmox host VLAN interfaces `vmbr1.10` (`10.10.10.254/24`, Management) and
`vmbr1.40` (`10.10.40.254/24`, Storage), and the OPNsense VM 100
(2 vCPU, 4 GB RAM, 40 GB disk, `local:iso/OPNsense-26.7-dvd-amd64.iso`
attached; `net0` WAN on `vmbr0`, `net1` trunk on `vmbr1` carrying VLANs
10-60). It imports the existing `vmbr1` into state on the first apply and needs
the `OpenTofuNetwork` token role. OPNsense OS installation and configuration
are still manual; the VM is created stopped with the installer ISO attached.
The ISO must exist in `local` ISO storage before applying. Details:
[docs/architecture/network.md](docs/architecture/network.md) and
[ADR 0004](docs/decisions/0004-proxmox-network-in-opentofu.md) /
[ADR 0005](docs/decisions/0005-opnsense-vm-in-opentofu.md).

```bash
cd environments/lab-network
cp terraform.tfvars.example terraform.tfvars   # git-ignored
$EDITOR terraform.tfvars
export PROXMOX_VE_API_TOKEN='opentofu@pve!lab=<secret>'   # or run `lab`
tofu init
tofu validate
tofu plan -out=lab-network.tfplan
tofu show lab-network.tfplan
# first apply: 1 to import (vmbr1), 2 to add, 1 to change, 0 to destroy
tofu apply lab-network.tfplan
rm lab-network.tfplan
```

## State

- **Where:** `environments/lab/terraform.tfstate` (plus `.backup`) on the
  operator's workstation. Local backend, git-ignored.
- **Never commit it:** it holds VM details, addresses and keys, and later on
  secrets. Git history is permanent.
- **Never share it between concurrent operators:** local state has no shared
  lock, and diverging copies lead to duplicate or destructive changes. One
  operator runs the lab for now.
- **Back it up** privately and encrypted. If the state is lost, the VM still
  exists, but OpenTofu no longer knows about it.
- **Later:** migrate to a remote backend with locking and client-side
  encryption. The steps are in
  [ADR 0002](docs/decisions/0002-local-state-for-lab.md).

## Safety rules

Details in [ADR 0003](docs/decisions/0003-infrastructure-safety-guardrails.md).

1. Always `plan -out`, then `show`, review, and `apply <planfile>`. Never `-auto-approve`.
2. Plan-time checks block: an ID outside `lab_vm_id_range`; an ID used by a VM
   without the `opentofu` tag; a source that isn't a template or is on the
   wrong node.
3. Never `tofu import` an existing production VM. Never add the `opentofu` tag to
   VMs by hand.
4. Changing `vm_id`, `node_name` or the template settings may **replace**
   (destroy and recreate) the VM. Read the plan.
5. No scripts, CI jobs or Makefiles in this repository run `apply` or `destroy`.
6. Network changes in `environments/lab-network` reload the node's network
   configuration and can briefly interrupt connectivity. Keep root/console
   access, back up `/etc/network/interfaces`, and leave `vmbr0` (uplink/current
   host management) unmanaged in this phase. That environment also manages the
   OPNsense VM 100, which has `protection = true` in Proxmox (clear it in a
   reviewed plan before any destroy/recreate).

## Testing and validation

```bash
# Formatting (whole repo)
tofu fmt -check -recursive

# Lab environment
cd environments/lab && tofu init && tofu validate

# Lab network environment
cd environments/lab-network && tofu init && tofu validate

# Module tests: offline, mocked provider, never contacts Proxmox
cd modules/proxmox-vm && tofu init && tofu test
```

The module tests check that each safety check rejects what it should (used
ID, ID out of range, non-template source, wrong node, unedited placeholders,
invalid input) and that valid input produces the expected plan.

Optional linters (not bundled): `tflint --recursive`, `checkov -d .` or
`trivy config .`.

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| `x509: certificate signed by unknown authority` | The Proxmox CA isn't trusted. See [TLS](#provider-configuration-and-tls) |
| `x509: certificate is valid for X, not Y` | The endpoint host isn't in the certificate SAN. Use the hostname or IP the certificate was issued for |
| `401 ... authentication failure` | `PROXMOX_VE_API_TOKEN` is unset or malformed. The format is `user@realm!tokenid=secret` |
| `403 Permission check failed (<path>, <privilege>)` | The role is missing that privilege on that path. With `privsep=1`, the ACL must be granted to the **token** too |
| `SAFETY: VM ID ... is already used by ...` | The chosen ID is taken. Pick a free ID inside `lab_vm_id_range` |
| `SAFETY: vm_id ... is outside the allowed range` | Adjust `vm_id` or `lab_vm_id_range` (on purpose) |
| `SAFETY: template_vm_id ... does not exist or is not a template` | Wrong ID, not converted with `qm template`, or the token lacks `VM.Audit` on it |
| `Template ... is on node ...` | Set `template_node_name`, or use the template's node |
| `storage 'local-lvm' does not exist` | Set `cloud_init_datastore_id` (and the `disk.datastore_id` override) to an existing datastore |
| Apply hangs on "waiting for QEMU agent" | `agent_enabled = true` but no agent runs in the guest. Set it to `false`, or install `qemu-guest-agent` in the template |
| VM has no IP address | DHCP or VLAN problem on the bridge. Check the console (`qm terminal <id>` with a serial console) and the DHCP lease for the MAC in `tofu output mac_addresses` |
| `ipv4_addresses` output is empty | Expected without the guest agent. Use the DHCP lease or a static IP |
| SSH `Permission denied` | Wrong key, or wrong user (the Debian default is `debian` unless `ci_user` is set) |
| Destroy hangs on shutdown | `stop_on_destroy = true` (the default) forces a stop. Check that it wasn't overridden |
| Second `tofu plan` shows changes right after apply | Provider or template drift. **Don't apply.** Note the attributes and investigate (often template disk or NIC settings). Report it before going further |
| `Error: Failed to query available provider packages` | No registry access. `tofu init` needs internet (or a provider mirror) |
| Lock file checksum mismatch on another OS | `tofu providers lock -platform=linux_amd64 -platform=darwin_arm64 ...` |

## Assumptions that need your input

| # | Needed | Where |
|---|---|---|
| 1 | Proxmox API endpoint URL (hostname matching the certificate) | `proxmox_endpoint` |
| 2 | Proxmox VE major version (8 or 9) for the role privileges | Token setup |
| 3 | Token setup: A (ACL `/`) or B (pool-scoped) | Token setup / `pool_id` |
| 4 | Node name | `node_name` |
| 5 | Template VM ID (and its node, if different) | `template_vm_id`, `template_node_name` |
| 6 | Datastore for the cloud-init drive (and the clone, if different) | `cloud_init_datastore_id`, `clone_datastore_id` |
| 7 | Reserved VM ID block for automation, and a free ID inside it | `lab_vm_id_range`, `vm_id` |
| 8 | Bridge (and VLAN, if any). Target VLAN plan: [docs/architecture/network.md](docs/architecture/network.md) | `network_bridge`, `network_vlan_id` |
| 9 | DHCP or a static IP/gateway/DNS | `ipv4_*`, `dns_*` |
| 10 | SSH public key and guest user | `ssh_public_keys`, `ci_user` |
| 11 | Is `qemu-guest-agent` in the template? | `agent_enabled` |
| 12 | Grow the boot disk? (interface, datastore, size, discard/iothread/ssd of the template) | `disk` |
| 13 | Remote state backend choice (later) | ADR 0002 |
| 14 | Confirm network design: VLAN IDs/subnets, Fritz!Box mode, OPNsense VM placement and NIC mapping | [Network architecture](docs/architecture/network.md) |
