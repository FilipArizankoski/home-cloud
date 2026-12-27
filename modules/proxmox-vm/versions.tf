terraform {
  required_version = ">= 1.10.0"

  required_providers {
    proxmox = {
      source = "bpg/proxmox"
      # The module is written and validated against 0.126.x. The provider is
      # pre-1.0 and may introduce breaking changes in minor releases, so the
      # calling environment pins the exact minor version (see
      # environments/*/versions.tf) and the lock file pins the checksum.
      version = ">= 0.126.0, < 1.0.0"
    }
  }
}
