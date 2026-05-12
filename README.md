# vm-manager

A bash CLI for managing libvirt VMs on a local Fedora/Linux host. Spins up Fedora and Ubuntu cloud images on a bridge network with cloud-init, supports k8s-style replicas, and hand-rolls libvirt XML so advanced features like SEV/SEV-SNP/TDX launchSecurity work out of the box.

## Requirements

Host must have, and the user must be in the `libvirt` group:

```
sudo dnf install -y libvirt-daemon-driver-qemu qemu-system-x86 \
                    libvirt-client qemu-img genisoimage xmlstarlet bats curl
sudo usermod -aG libvirt $USER
# log out and back in
```

A host bridge interface (e.g., `br0`) must exist and be bridged to your LAN NIC.

## Quick start

```
# One Fedora 44 VM with defaults (2 vCPU, 2G RAM, 20G root, auto-bridge)
./vm-manager create demo --os Fedora44

# Three Ubuntu 24.04 replicas for a k8s cluster
./vm-manager create node --os Ubuntu24.04 --replicas 3 --cpus 4 --memory 8G --disk 40G

# Wipe and rebuild
./vm-manager redeploy demo

# See everything
./vm-manager list

# Tear down
./vm-manager destroy demo -y
```

## Subcommands

| Command | Purpose |
|---|---|
| `create <name>` | Create a VM or N replicas (`--replicas`) |
| `redeploy <name>` | Wipe root disk, reuse seed.iso, redefine, restart |
| `destroy <name>` | Stop, undefine, delete state |
| `list` | Show managed VMs |
| `ip <name>` | Print discovered IP |
| `ssh <name>` | SSH using discovered IP and default user |
| `console <name>` | Attach to serial console (interactive) |
| `images list/pull/rm` | Manage cached cloud images |

Run `./vm-manager <sub> --help` for flags.

## State layout

- `/var/lib/libvirt/images/cloud/` - cached base images
- `/var/lib/libvirt/images/vm-manager/<name>/` - per-VM `disk0.qcow2`, `seed.iso`, `domain.xml`, `.meta`

## Design

See the design spec at `interview-prep/Claude/2026-05-12-vm-manager-design.md` in the Obsidian vault.

## Tests

```
bats tests/
```

Tests with `skip_if_no_qemu_img` will skip if qemu-img isn't installed. Bridge / virsh tests use mock functions and run hermetically.
