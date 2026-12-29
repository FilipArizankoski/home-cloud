# ADR 0005: OPNsense VM created by OpenTofu

- Status: Accepted
- Date: 2026-12-29

## Context

OPNsense VM 100 was a manually created placeholder: 3 GiB RAM, a 16 GiB blank
disk and the installer ISO attached. OPNsense itself is not installed yet. The
network architecture needs a reproducible firewall VM with the planned VLAN
trunk and known sizing.

The old VM was stopped and its disk was completely blank (no data), so it could
be replaced safely.

## Decision

1. `environments/lab-network` also manages the OPNsense VM as
   `proxmox_virtual_environment_vm.opnsense` (VM ID 100, name `opnsense`):
   - 2 vCPU (1 socket, `x86-64-v2-AES`), 4096 MiB RAM, 40 GiB qcow2 disk on
     `local` (`scsi0`, `virtio-scsi-single`, iothread);
   - installer ISO `local:iso/OPNsense-26.7-dvd-amd64.iso` attached on `ide2`;
     boot order `scsi0`, `ide2`, `net0`;
   - tags `opentofu`, `opnsense`; `on_boot = true`, `protection = true`,
     `started = false`;
   - `net0`: virtio WAN on `vmbr0` (untagged uplink toward the Fritz!Box);
   - `net1`: virtio LAN trunk on `vmbr1`, `queues = 2`,
     `trunks = 10;20;30;40;50;60` (all planned VLANs).
2. The old blank manually created VM 100 was destroyed and recreated by
   OpenTofu (not imported). Its config was backed up on the Proxmox host first.
3. OPNsense OS installation and configuration (admin access, WAN address, VLAN
   interfaces with `.1` gateways, DHCP/DNS, firewall rules) remain manual and
   future work. The VM is left stopped after creation so the installer is only
   booted when intended.

## Consequences

- The `environments/lab-network` state now contains the firewall VM as well as
  the host network. `protection = true` makes Proxmox refuse deleting the VM
  until protection is cleared in a reviewed plan.
- The ISO file must be present in the `local` ISO storage before `tofu apply`.
- The VM is not a cloud-init image: there is no cloud-init drive and no guest
  agent configuration; installation goes through the console/VNC.
- ADR 0004 point 3 (OPNsense VM manual) is superseded in part: only the OS
  installation and OPNsense configuration remain manual.
