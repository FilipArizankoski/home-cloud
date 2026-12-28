# Network architecture

> **Status: target design, not yet built.** This page records the planned
> network topology so that VM placement, VLAN tags and firewall rules stay
> consistent as the platform grows. The current milestone only clones one test
> VM onto an existing bridge/VLAN; it does not create the OPNsense VM, bridges,
> VLANs or any of the workloads below.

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
  bridge (trunked physical NIC/switch port). The Proxmox host itself has an IP
  address on the **Management VLAN (10)** and on the **Storage VLAN (40)**, and
  on no other VLAN.

## VLAN plan

The IDs and subnets below are **proposed placeholders**: confirm them against
the physical switch, OPNsense configuration and any existing network before
using them. Address convention per VLAN:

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
| `network_bridge` | Existing VLAN-aware Proxmox bridge, for example `vmbr0` |
| `network_vlan_id` | VLAN tag from the plan above; `null` means untagged |
| `network_firewall` | Enables the Proxmox NIC firewall (only effective if the datacenter/VM firewall is enabled) |

The OPNsense VM, bridges, VLANs and firewall rules are infrastructure this
repository expects to exist (or that will be managed by a future module); it
never creates or changes them. The lab test VM uses whichever bridge/VLAN is
configured in `environments/lab/terraform.tfvars`.

## Open questions (need input)

- Final VLAN IDs and subnets (the `.1`/`.254` split between OPNsense and
  Proxmox is fixed), and DHCP/static addressing for workloads.
- Whether the Fritz!Box stays a router or becomes a modem/bridge in front of
  OPNsense.
- OPNsense VM node, VM ID and NIC mapping (WAN/LAN), and whether it should be
  managed by OpenTofu later.
- Which physical NIC and switch port trunk the VLANs (the Proxmox host itself
  is reachable on the Management and Storage VLANs only).
- Per-VLAN DNS resolver/domain and NTP source (likely OPNsense or a service in
  the Services VLAN).
