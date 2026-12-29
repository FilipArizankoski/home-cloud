provider "proxmox" {
  endpoint = var.proxmox_endpoint

  # TLS verification is ON by default. Prefer trusting the Proxmox CA (or a
  # publicly trusted certificate) over disabling verification. See README.
  insecure = var.proxmox_insecure

  # Authentication is intentionally NOT configured here. The provider reads the
  # API token from the environment, so it never lands in a file or in VCS:
  #
  #   export PROXMOX_VE_API_TOKEN='opentofu@pve!lab=<token-secret-uuid>'
  #
  # No `ssh` block: network changes are made through the Proxmox API.
}
