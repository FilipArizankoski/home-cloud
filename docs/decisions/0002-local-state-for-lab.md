# ADR 0002: Local state for the initial lab environment

- Status: Accepted (temporary)
- Date: 2026-12-18

## Context

OpenTofu records the mapping between configuration and real objects in a
**state** file. No remote backend (object storage, PostgreSQL, etc.) has been
chosen or provisioned yet. The first milestone is one test VM, run by one operator.

## Decision

Use the default **local backend** for `environments/lab` until a remote backend
has been selected and set up.

- Location: `environments/lab/terraform.tfstate` (previous version in
  `terraform.tfstate.backup`), on the operator's workstation.
- Lock: `.terraform.tfstate.lock.info` while a command runs. This only protects
  against concurrent runs on the **same machine**.

## Why state must never be committed to Git

- It holds the full resource attributes: VM configuration, MAC and IP addresses,
  SSH public keys, cloud-init settings and, as the platform grows, real secrets
  (passwords, keys, tokens from other resources). Git history is permanent and
  copied to every clone.
- Merging state files breaks them. State is data, not source code.
- `.gitignore` excludes `*.tfstate*`, `*.tfplan` and `*.tfvars`.

## Why state must not be shared between concurrent operators

- Local state has no shared lock. Two operators with their own copies can both
  plan and apply. Each copy then diverges from reality. The result is duplicate
  creation attempts, or worse, one operator's apply "fixing" or **destroying**
  resources that the other state doesn't know about.
- Passing copies around (chat, USB, shared drives) leaks the contents and gives
  you stale state.
- Rule for now: **one designated operator** runs the lab environment from one
  machine. The state file is backed up privately (encrypted).

## Migration path to a remote backend (later)

1. Choose a backend that supports **locking** and is hosted in the EU or on-premises:
   - `s3` backend on S3-compatible storage (for example MinIO, Ceph RGW or Garage),
     with `use_lockfile = true` for native locking (OpenTofu >= 1.10), or
   - `pg` backend (PostgreSQL, with built-in advisory locking), or
   - `http` backend (for example GitLab-managed state).
2. Turn on OpenTofu **client-side state encryption** (`terraform { encryption { ... } }`)
   so the backend operator can't read the state. This matters for sovereignty.
3. Add the `backend` block to `environments/lab/versions.tf`. Credentials go in
   environment variables, not files.
4. Run `tofu init -migrate-state`, confirm the copy, then check with `tofu state list`
   and a `tofu plan` that shows **no changes**.
5. Securely delete the local `terraform.tfstate*` files.
6. Give each environment its own state key or path. Never share one state
   between environments.
