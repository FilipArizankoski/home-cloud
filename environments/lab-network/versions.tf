terraform {
  required_version = ">= 1.10.0"

  required_providers {
    proxmox = {
      source = "bpg/proxmox"
      # Pre-1.0 provider: minor releases may contain breaking changes, so only
      # patch upgrades are allowed automatically. Bump deliberately after
      # reading the provider CHANGELOG, then run `tofu init -upgrade`.
      version = "~> 0.126.0"
    }
  }

  # State: local backend for the initial lab (terraform.tfstate in this
  # directory, git-ignored). See docs/decisions/0002-local-state-for-lab.md
  # for the migration path to a remote backend.
}
