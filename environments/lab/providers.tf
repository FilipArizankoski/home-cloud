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
  # No `ssh` block: cloning, cloud-init and disk resize all go through the API.
  # An SSH connection is only needed for features such as snippet uploads or
  # disk image imports, which this configuration does not use.
}
