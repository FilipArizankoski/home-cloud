# ADR 0004: Proxmox VLAN bridge and host VLAN interfaces in OpenTofu

- Status: Accepted (OPNsense VM part superseded in part by ADR 0005)
- Date: 2026-12-28

## Context

The network architecture (`docs/architecture/network.md`) puts all VLAN policy
on OPNsense and gives the Proxmox host addresses only on the Management
(VLAN 10) and Storage (VLAN 40) networks, using the last usable address
(`.254`) while OPNsense takes the first usable address (`.1`).

On `homelab`, `vmbr0` is the untagged uplink bridge on `nic0` carrying the
host's current management address (`192.168.178.155/24`). `vmbr1` was an empty
bridge already attached to the OPNsense VM's LAN NIC; `vmbr2` is unused.
The lab API token (`OpenTofuLab`) intentionally lacks `Sys.Modify` and
`SDN.Allocate`, so it could not create network interfaces.

## Decision

1. **Internal VLANs use one VLAN-aware bridge, `vmbr1`** (ports none,
   `bridge-vids 10 20 30 40 50 60`). No physical trunk is configured yet; the
   VLANs currently connect OPNsense and workload VMs inside the host only.
2. **`environments/lab-network`** is a separate root module with its own local
   state. It manages `vmbr1` (imported into state on first apply) and the host
   VLAN interfaces:
   - `vmbr1.10` = `10.10.10.254/24` (Management VLAN 10)
   - `vmbr1.40` = `10.10.40.254/24` (Storage VLAN 40)

   It uses the non-deprecated `bpg/proxmox` resources
   `proxmox_network_linux_bridge` and `proxmox_network_linux_vlan`. Neither host
   VLAN interface has a gateway; the host's default route stays on `vmbr0`
   during the transition.
3. **The OPNsense VM (VM 100) stays manual** and is not imported into OpenTofu.
   Its WAN NIC `net0` is on `vmbr0`; its LAN NIC `net1` is configured as trunk
   on `vmbr1` (`trunks=10;20;30;40;50;60`). OPNsense's own configuration
   (VLAN interfaces, `.1` gateways, DHCP/DNS, firewall rules) is future work.
4. **Narrow privilege exception to ADR 0003:** a separate `OpenTofuNetwork`
   role with only `Sys.Modify` is granted on `/nodes/<NODE>` (not `/`) to
   `opentofu@pve` and its token. The `OpenTofuLab` role keeps its existing
   least-privilege set (no `Sys.Modify`, no `SDN.Allocate`).
5. VM attachment to VLANs continues to use `modules/proxmox-vm` with
   `network_bridge = "vmbr1"` and `network_vlan_id = <10..60>`.

## Consequences

- Network changes reload the node's network configuration and can briefly
  interrupt connectivity. Back up `/etc/network/interfaces`, keep root/console
  access available, and review saved plans; `vmbr0` is deliberately left
  outside OpenTofu management in this phase.
- `vmbr1` is now in state. Removing it from configuration would plan a destroy
  of the bridge; check plans for `must be replaced`/destroy before applying.
- The host has no route via OPNsense on the VLANs yet; reaching the Management
  VLAN from admin/VPN clients requires OPNsense plus a later default-route or
  policy-routing decision for the host.
- `environments/lab-network` uses local state for now; the migration path in
  ADR 0002 applies once a remote backend is chosen.
