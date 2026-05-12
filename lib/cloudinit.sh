# lib/cloudinit.sh - render cloud-init NoCloud user-data/meta-data and pack into seed.iso.
# Requires lib/log.sh sourced first.

# render_user_data <hostname> <username> <ssh-key-path>
render_user_data() {
  local hostname="$1" username="$2" key_path="$3" key
  key="$(<"$key_path")"
  cat <<EOF
#cloud-config
hostname: ${hostname}
users:
  - name: ${username}
    sudo: ALL=(ALL) NOPASSWD:ALL
    shell: /bin/bash
    ssh_authorized_keys:
      - ${key}
package_update: true
packages:
  - qemu-guest-agent
runcmd:
  - systemctl enable --now qemu-guest-agent
growpart:
  mode: auto
  devices: ['/']
resize_rootfs: true
EOF
}

# render_meta_data <vmname> <hostname>
render_meta_data() {
  local vmname="$1" hostname="$2"
  local iid
  iid="${vmname}-$(tr -dc 'a-z0-9' </dev/urandom | head -c8 || true)"
  cat <<EOF
instance-id: ${iid}
local-hostname: ${hostname}
EOF
}

# build_seed_iso <vmname> <hostname> <username> <ssh-key-path> <out-iso>
build_seed_iso() {
  local vmname="$1" hostname="$2" username="$3" key="$4" out="$5"
  local workdir; workdir="$(mktemp -d)"
  trap "rm -rf '$workdir'" RETURN

  render_user_data "$hostname" "$username" "$key" > "${workdir}/user-data"
  render_meta_data "$vmname" "$hostname" > "${workdir}/meta-data"

  genisoimage -quiet -output "$out" -volid cidata -joliet -rock \
    "${workdir}/user-data" "${workdir}/meta-data"
}

# default_cloud_user <os> -> default cloud-init username
default_cloud_user() {
  local os="$1" parsed family
  parsed="$(parse_os "$os")" || return 1
  family="${parsed% *}"
  case "$family" in
    fedora) echo "fedora" ;;
    ubuntu) echo "ubuntu" ;;
    *) return 1 ;;
  esac
}
