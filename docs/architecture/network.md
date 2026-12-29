# Network architecture

> **Status: Proxmox side implemented, OPNsense side still to build.** The
> internal VLAN bridge `vmbr1`, the Proxmox host VLAN interfaces and the
> OPNsense VM (VM 100) are managed by OpenTofu in `environments/lab-network`
> (see [ADR 0004](../decisions/0004-proxmox-network-in-opentofu.md) and
> [ADR 0005](../decisions/0005-opnsense-vm-in-opentofu.md)). The OPNsense VM
> has a 40 GB blank disk and the OPNsense 26.7 installer ISO attached, but
> OPNsense is not installed/configured yet; routing, VLAN gateways, DHCP/DNS
> and firewall rules below are still target design.

## Topology

```
internet
    │
    ▼
[Fritz!Box]
    │
    ▼
[Proxmox Host]
    │
    ├── OPNsense VM
    │     ├── WAN
    │     └── LAN/VLANs
    │
    ├── Management Network
    │
    ├── Services VLAN
    │     ├── Reverse Proxy
    │     ├── Monitoring
    │     └── Internal Services
    │
    ├── Application VLAN
    │     ├── Nextcloud
    │     ├── Home Assistant
    │     └── Containers
    │
    ├── Storage VLAN
    │     └── Backup Services
    │
    ├── LLM VLAN
    │     └── Local LLM runtime and model API
    │
    └── Bots VLAN
          └── Bots and automation agents
```

- **Fritz!Box** is the uplink to the internet. Only traffic for the reverse
  proxy is forwarded through it to OPNsense.
- **OPNsense VM** is the router and firewall for the internal networks. It has
  a WAN interface toward the Fritz!Box and one LAN/VLAN interface per network
  below. **All network policies (inter-VLAN rules, internet ingress/egress) are
  implemented on OPNsense**, not on Proxmox.
- **Proxmox host** sits behind the Fritz!Box and hosts OPNsense and all
  workloads. The workloads are attached to the VLANs through a VLAN-aware
  bridge `vmbr1` (currently virtual, no physical VLAN trunk yet). The Proxmox
  host itself has an IP address on the **Management VLAN (10)** and on the
  **Storage VLAN (40)**, and on no other VLAN.

## VLAN plan

The IDs and subnets below are the **current lab plan** (originally proposed
placeholders): confirm them against the physical switch, OPNsense configuration
and any existing network before extending beyond the virtual bridge. Address
convention per VLAN:

- **First usable address** in each subnet (`.1`, e.g. `10.10.10.1`) belongs to
  the **OPNsense VM** and is the VLAN gateway.
- **Last usable address** in each subnet (`.254`, e.g. `10.10.10.254`) belongs to
  the **Proxmox host**, on the VLANs where the host has an address (Management
  and Storage).

| VLAN (proposed) | Name | Subnet (proposed) | Workloads | Exposure |
|---|---|---|---|---|
| 10 | Management | `10.10.10.0/24` | Proxmox host, OPNsense LAN, out-of-band admin | Admin clients/VPN only; never from the internet |
| 20 | Services | `10.10.20.0/24` | Reverse proxy, monitoring, internal services | Reverse proxy only, via inbound 443 from the Fritz!Box |
| 30 | Application | `10.10.30.0/24` | Nextcloud, Home Assistant, containers | Internal only; published through the reverse proxy |
| 40 | Storage | `10.10.40.0/24` | Proxmox host, backup services, storage traffic | Internal only; restricted to storage/backup peers |
| 50 | LLM | `10.10.50.0/24` | Local LLM runtime and model API | Internal only; no direct internet ingress |
| 60 | Bots | `10.10.60.0/24` | Bots and automation agents | Internal only; outbound egress only as explicitly allowed |

## Proxmox implementation (current)

The Proxmox side is being built on `homelab` (PVE 9.1.1). Configuration
details:

| Object | Configuration | Managed by |
|---|---|---|
| `vmbr0` | Untagged uplink bridge on physical `nic0`; host `192.168.178.155/24`, gateway `192.168.178.1` (Fritz!Box) | Manual (pre-existing) |
| `vmbr1` | Internal VLAN-aware bridge, ports none, `bridge-vids 10 20 30 40 50 60` | OpenTofu (`environments/lab-network`, imported) |
| `vmbr1.10` | Proxmox host on Management VLAN 10: `10.10.10.254/24`, no gateway | OpenTofu |
| `vmbr1.40` | Proxmox host on Storage VLAN 40: `10.10.40.254/24`, no gateway | OpenTofu |
| OPNsense VM 100 | 2 vCPU, 4 GB RAM, 40 GB disk (`scsi0`); installer ISO `local:iso/OPNsense-26.7-dvd-amd64.iso` on `ide2`; tags `opentofu`, `opnsense`; `on_boot = true`, `protection = true`, currently stopped | OpenTofu (`environments/lab-network`); OS install/config manual |
| OPNsense VM 100 `net0` | WAN on `vmbr0` | OpenTofu |
| OPNsense VM 100 `net1` | LAN trunk on `vmbr1`, `trunks=10;20;30;40;50;60` (carries all planned VLANs) | OpenTofu |

- Workload VMs attach to `vmbr1` with `network_vlan_id` 10, 20, 30, 40, 50 or
  60 (see [How this maps to this repository](#how-this-maps-to-this-repository)).
- Once installed, OPNsense creates one VLAN interface per network on its LAN
  trunk and takes the `.1` gateway address of each subnet (for example
  `10.10.10.1` on Management).
- The host VLAN interfaces intentionally have **no gateway**: the default route
  stays on `vmbr0` during the transition. Moving the host's management path
  behind OPNsense is still an open question.
- `vmbr2` exists but is unused and not managed by OpenTofu.

## Traffic rules (target)

- **All network policies are enforced on OPNsense.** Proxmox does not act as a
  policy enforcement point; its firewall stays out of the path between VLANs.
- **Default deny between VLANs.** Only the flows listed here are allowed by
  OPNsense; everything else is dropped and logged.
- **Internet ingress:** Fritz!Box port forward (443) → OPNsense → reverse proxy
  in the Services VLAN. No other service is reachable from the internet.
- **Management:** reachable only from admin clients/VPN. Application, Services,
  Storage, LLM and Bots VLANs cannot reach it.
- **Services:** workloads may be reached by the reverse proxy and by other
  internal VLANs only on required ports (for example monitoring scrape and
  logging).
- **Application:** reachable from the reverse proxy; may reach Services
  (databases, internal APIs), Storage (backups) and the LLM API.
- **Storage:** isolated to storage clients and backup targets; no internet
  access and no generic access from other VLANs.
- **LLM:** reachable only from the Application and Bots VLANs on the inference
  API port; no internet ingress. Outbound egress is disabled unless the chosen
  runtime needs it for model downloads, which should be a deliberate, temporary
  rule.
- **Bots:** may reach external APIs outbound if required, plus Application and
  LLM services they depend on. No internet ingress and no access to Management
  or Storage.

## How this maps to this repository

`modules/proxmox-vm` attaches the VM's first NIC to an **existing** bridge and
optionally tags it with a VLAN:

| Module input | Meaning |
|---|---|
| `network_bridge` | Existing VLAN-aware Proxmox bridge, for example `vmbr1` |
| `network_vlan_id` | VLAN tag from the plan above; `null` means untagged |
| `network_firewall` | Enables the Proxmox NIC firewall (only effective if the datacenter/VM firewall is enabled) |

`environments/lab-network` manages the internal VLAN-aware bridge `vmbr1`, the
host VLAN interfaces `vmbr1.10` / `vmbr1.40` and the OPNsense VM 100 through
`bpg/proxmox` (`proxmox_network_linux_bridge`, `proxmox_network_linux_vlan`,
`proxmox_virtual_environment_vm`). The OPNsense OS installation and
configuration (VLAN interfaces, gateways, DHCP/DNS, firewall rules) remain
manual and are not managed by this repository yet. The lab test VM uses
whichever bridge/VLAN is configured in `environments/lab/terraform.tfvars`.

## Open questions (need input)

- Final VLAN IDs/subnets for anything beyond the virtual bridge (the
  `.1`/`.254` split between OPNsense and Proxmox is fixed), and DHCP/static
  addressing for workloads.
- Whether the Fritz!Box stays a router or becomes a modem/bridge in front of
  OPNsense.
- OPNsense installation and configuration on VM 100 (admin access, WAN address,
  VLAN interfaces with `.1` gateways, DHCP/DNS, firewall rules); the VM
  hardware and NICs are now managed by OpenTofu.
- Which physical NIC and switch port trunk the VLANs (currently `vmbr1` is a
  virtual bridge only), and how the Proxmox host's management/default route
  moves behind OPNsense on the Management VLAN.
- Per-VLAN DNS resolver/domain and NTP source (likely OPNsense or a service in
  the Services VLAN).
