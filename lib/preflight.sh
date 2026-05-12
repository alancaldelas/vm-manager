# lib/preflight.sh - preflight checks. Requires lib/log.sh sourced first.

require_cmd() {
  local cmd="$1"
  if ! command -v "$cmd" >/dev/null 2>&1; then
    log_error "missing required command: $cmd"
    return 1
  fi
}

require_ssh_key() {
  local path="$1"
  if [[ ! -r "$path" ]]; then
    log_error "ssh public key not readable at: $path"
    return 1
  fi
}

# Verifies all the binaries the tool needs.
preflight_commands() {
  require_cmd virsh || return 1
  require_cmd qemu-img || return 1
  require_cmd genisoimage || return 1
  require_cmd curl || return 1
  require_cmd sha256sum || return 1
  require_cmd flock || return 1
  require_cmd timeout || return 1
  require_cmd xmlstarlet || return 1
}

# Verifies libvirtd is reachable on qemu:///system without sudo.
preflight_libvirt() {
  if ! virsh -c qemu:///system version >/dev/null 2>&1; then
    log_error "cannot reach libvirtd on qemu:///system without sudo. Add yourself to the libvirt group: sudo usermod -aG libvirt \$USER (then log out and back in)."
    return 1
  fi
}

# Default ssh key path: prefer id_ed25519.pub, fall back to first id_*.pub.
default_ssh_key() {
  local home="${HOME:?HOME not set}"
  if [[ -r "${home}/.ssh/id_ed25519.pub" ]]; then
    echo "${home}/.ssh/id_ed25519.pub"
    return 0
  fi
  local f
  for f in "${home}"/.ssh/id_*.pub; do
    [[ -r "$f" ]] && echo "$f" && return 0
  done
  return 1
}
