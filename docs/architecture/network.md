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
  below.
- **Proxmox host** sits behind the Fritz!Box and hosts OPNsense and all
  workloads. The workloads are attached to the VLANs through a VLAN-aware
  bridge (trunked physical NIC/switch port).

## VLAN plan

The IDs and subnets below are **proposed placeholders**: confirm them against
the physical switch, OPNsense configuration and any existing network before
using them. Gateways (`.1`) live on the OPNsense VM unless noted otherwise.

| VLAN (proposed) | Name | Subnet (proposed) | Workloads | Exposure |
|---|---|---|---|---|
| 10 | Management | `10.10.10.0/24` | Proxmox host, OPNsense LAN, out-of-band admin | Admin clients/VPN only; never from the internet |
| 20 | Services | `10.10.20.0/24` | Reverse proxy, monitoring, internal services | Reverse proxy only, via inbound 443 from the Fritz!Box |
| 30 | Application | `10.10.30.0/24` | Nextcloud, Home Assistant, containers | Internal only; published through the reverse proxy |
| 40 | Storage | `10.10.40.0/24` | Backup services, storage traffic | Internal only; restricted to storage/backup peers |
| 50 | LLM | `10.10.50.0/24` | Local LLM runtime and model API | Internal only; no direct internet ingress |
| 60 | Bots | `10.10.60.0/24` | Bots and automation agents | Internal only; outbound egress only as explicitly allowed |

## Traffic rules (target)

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

- Final VLAN IDs, subnets, gateways and DHCP/static addressing for each network.
- Whether the Fritz!Box stays a router or becomes a modem/bridge in front of
  OPNsense.
- OPNsense VM node, VM ID and NIC mapping (WAN/LAN), and whether it should be
  managed by OpenTofu later.
- Which physical NIC and switch port trunk the VLANs, and which VLANs need to
  reach the Proxmox host itself (Management only, or also Storage).
- Per-VLAN DNS resolver/domain and NTP source (likely OPNsense or a service in
  the Services VLAN).
