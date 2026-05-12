# lib/vm.sh - top-level VM orchestration. Requires log, disk, images, cloudinit, xml,
# network, console modules sourced first.

vm_state_base() {
  echo "${VM_MANAGER_STATE_BASE:-/var/lib/libvirt/images/vm-manager}"
}

# validate_vm_name <name>
# Reject names that could traverse paths, contain shell metacharacters, or
# confuse libvirt. Permits letters, digits, dot, dash, underscore.
# Must start with a letter or digit.
validate_vm_name() {
  local name="${1:-}"
  if [[ -z "$name" || ! "$name" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]]; then
    log_error "invalid VM name: '${name}' (must match ^[A-Za-z0-9][A-Za-z0-9._-]*$)"
    return 1
  fi
}

vm_state_dir() {
  validate_vm_name "$1" || return 1
  printf '%s/%s\n' "$(vm_state_base)" "$1"
}

write_meta() {
  local name="$1" os="$2"
  local dir; dir="$(vm_state_dir "$name")"
  echo "$os" > "${dir}/.meta"
}

read_meta() {
  local name="$1"
  local dir; dir="$(vm_state_dir "$name")"
  [[ -r "${dir}/.meta" ]] || return 1
  cat "${dir}/.meta"
}

# vm_create_one <name> <hostname> [args...]
# Creates a single VM. Called per replica from vm_create.
vm_create_one() {
  local name="$1" hostname="$2"; shift 2
  local os cpus memory disk_size ssh_key user bridge wait_secs no_verify
  local firmware machine cpu_mode launch_sec hugepages
  local -a data_disks=() nics=()

  os="$1"; cpus="$2"; memory="$3"; disk_size="$4"; ssh_key="$5"; user="$6"
  bridge="$7"; wait_secs="$8"; no_verify="$9"
  firmware="${10}"; machine="${11}"; cpu_mode="${12}"; launch_sec="${13}"; hugepages="${14}"
  shift 14
  # Remaining args alternate flags for data disks / nics
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --data-disk) data_disks+=("$2"); shift 2 ;;
      --nic) nics+=("$2"); shift 2 ;;
      *) shift ;;
    esac
  done

  if [[ ${#nics[@]} -eq 0 ]]; then
    nics+=("$bridge")
  fi

  local state_dir; state_dir="$(vm_state_dir "$name")"
  if [[ -e "${state_dir}" ]]; then
    log_error "VM state already exists at ${state_dir}; pick a different name or destroy it first"
    return 1
  fi
  mkdir -p "$state_dir"

  log_step "ensuring cloud image $os is cached"
  local base; base="$(ensure_image "$os")" || return 1
  write_meta "$name" "$os"

  log_step "creating root disk (clone of $base)"
  create_thin_clone "$base" "${state_dir}/disk0.qcow2"
  resize_disk "${state_dir}/disk0.qcow2" "$disk_size"

  local i=1
  for d_size in "${data_disks[@]}"; do
    log_step "creating data disk $i (${d_size})"
    create_blank_disk "${state_dir}/disk${i}.qcow2" "$d_size"
    i=$((i + 1))
  done

  log_step "rendering cloud-init seed iso"
  build_seed_iso "$name" "$hostname" "$user" "$ssh_key" "${state_dir}/seed.iso"

  log_step "building libvirt XML"
  local xml_args=(
    --name "$name"
    --cpus "$cpus"
    --memory "$memory"
    --root-disk "${state_dir}/disk0.qcow2"
    --seed-iso "${state_dir}/seed.iso"
    --machine "$machine"
    --cpu-mode "$cpu_mode"
    --firmware "$firmware"
  )
  for i in $(seq 1 "${#data_disks[@]}"); do
    xml_args+=(--data-disk "${state_dir}/disk${i}.qcow2")
  done
  for n in "${nics[@]}"; do
    xml_args+=(--nic-bridge "$n")
  done
  [[ -n "$launch_sec" ]] && xml_args+=(--launch-security "$launch_sec")
  [[ "$hugepages" == "true" ]] && xml_args+=(--hugepages)

  build_domain_xml "${xml_args[@]}" > "${state_dir}/domain.xml"

  log_step "defining and starting $name"
  virsh define "${state_dir}/domain.xml" >/dev/null
  virsh start "$name" >/dev/null

  if [[ "$no_verify" == "true" ]]; then
    log_info "$name started (verification skipped)"
    return 0
  fi

  log_step "waiting up to ${wait_secs}s for IP"
  local ip
  if ip="$(wait_for_ip "$name" "$wait_secs")"; then
    log_info "$name is up at $ip"
    echo "$ip"
    return 0
  fi

  log_warn "no IP via agent/arp after ${wait_secs}s; falling back to console scrape"
  local console_out
  console_out="$(scrape_console "$name" 30)"
  if ip="$(echo "$console_out" | extract_ip_from_console 2>/dev/null)"; then
    if ping -c1 -W2 "$ip" >/dev/null 2>&1; then
      log_info "$name is up at $ip (via console)"
      echo "$ip"
      return 0
    fi
  fi
  log_error "$name: could not discover IP. Last console output:"
  echo "$console_out" | tail -n 50 >&2
  return 1
}

# vm_create <name> <replicas> <other-args...>
vm_create() {
  local name="$1" replicas="$2"; shift 2
  if [[ "$replicas" -le 1 ]]; then
    vm_create_one "$name" "$name" "$@"
    return $?
  fi
  local rc=0 i
  for i in $(seq 1 "$replicas"); do
    local vmname="${name}-${i}"
    if ! vm_create_one "$vmname" "$vmname" "$@"; then
      rc=1
    fi
  done
  return "$rc"
}

# extract_root_disk_size_bytes <path-to-qcow2> -> echoes size in bytes via qemu-img
# (We re-extract from the qcow2 itself rather than parse XML disk size, since libvirt
# XML doesn't always carry capacity. The qcow2 virtual-size is authoritative.)
# Fails loudly with non-zero exit if the size can't be parsed. Critical for redeploy:
# silently returning empty would shrink the redeployed VM to the base image's default size.
extract_root_disk_size_bytes() {
  local qcow="$1" json bytes
  json="$(qemu-img info --output=json "$qcow")" || { log_error "qemu-img info failed on $qcow"; return 1; }
  bytes="$(echo "$json" | awk -F'[:,]' '/"virtual-size"/ {gsub(/[[:space:]]/, "", $2); print $2; exit}')"
  if [[ ! "$bytes" =~ ^[0-9]+$ ]]; then
    log_error "could not parse virtual-size from qemu-img info on $qcow"
    return 1
  fi
  echo "$bytes"
}

vm_redeploy() {
  local name="$1"
  local state_dir; state_dir="$(vm_state_dir "$name")"

  for f in disk0.qcow2 seed.iso domain.xml .meta; do
    [[ -e "${state_dir}/${f}" ]] || { log_error "missing ${state_dir}/${f}; cannot redeploy"; return 1; }
  done

  local os; os="$(read_meta "$name")"
  log_step "ensuring base image $os is cached"
  local base; base="$(ensure_image "$os")" || return 1

  # Refresh XML if domain is defined.
  if virsh dominfo "$name" >/dev/null 2>&1; then
    log_step "refreshing saved domain.xml from libvirt"
    virsh dumpxml --inactive "$name" > "${state_dir}/domain.xml.new"
    mv "${state_dir}/domain.xml.new" "${state_dir}/domain.xml"
  fi

  # Capture root disk size before wiping. Fail hard if we can't read it,
  # otherwise the redeployed VM would silently shrink to the base image size.
  local root_bytes; root_bytes="$(extract_root_disk_size_bytes "${state_dir}/disk0.qcow2")" || return 1

  # Stop and undefine.
  if virsh domstate "$name" 2>/dev/null | grep -q running; then
    log_step "destroying running domain $name"
    virsh destroy "$name" >/dev/null
  fi
  if virsh dominfo "$name" >/dev/null 2>&1; then
    log_step "undefining $name"
    virsh undefine "$name" --nvram >/dev/null 2>&1 || virsh undefine "$name" >/dev/null
  fi

  # Recreate root disk
  log_step "wiping and recreating disk0 from backing $base"
  rm -f "${state_dir}/disk0.qcow2"
  create_thin_clone "$base" "${state_dir}/disk0.qcow2"
  qemu-img resize -q "${state_dir}/disk0.qcow2" "$root_bytes"

  # Define + start + verify
  log_step "defining and starting $name"
  virsh define "${state_dir}/domain.xml" >/dev/null
  virsh start "$name" >/dev/null

  log_step "waiting for IP"
  local ip
  if ip="$(wait_for_ip "$name" 180)"; then
    log_info "$name is up at $ip"
    echo "$ip"
    return 0
  fi
  log_error "$name redeployed but no IP discovered"
  return 1
}

vm_destroy() {
  local name="$1" assume_yes="${2:-false}"
  local state_dir; state_dir="$(vm_state_dir "$name")"

  if [[ "$assume_yes" != "true" ]]; then
    read -r -p "Destroy ${name} and delete all on-disk state at ${state_dir}? [y/N] " ans
    [[ "${ans,,}" == "y" || "${ans,,}" == "yes" ]] || { log_info "aborted"; return 1; }
  fi

  if virsh domstate "$name" 2>/dev/null | grep -q running; then
    virsh destroy "$name" >/dev/null
  fi
  if virsh dominfo "$name" >/dev/null 2>&1; then
    virsh undefine "$name" --nvram >/dev/null 2>&1 || virsh undefine "$name" >/dev/null
  fi
  rm -rf "$state_dir"
  log_info "destroyed $name"
}

vm_list() {
  local base; base="$(vm_state_base)"
  [[ -d "$base" ]] || { log_info "no vm-manager VMs"; return 0; }
  printf '%-20s %-10s %-15s %s\n' "NAME" "STATE" "IP" "OS"
  local d
  for d in "${base}"/*; do
    [[ -d "$d" ]] || continue
    local name; name="$(basename "$d")"
    local state="undefined" ip="-" os
    os="$(cat "${d}/.meta" 2>/dev/null || echo '?')"
    if virsh dominfo "$name" >/dev/null 2>&1; then
      state="$(virsh domstate "$name" 2>/dev/null)"
    fi
    if [[ "$state" == "running" ]]; then
      ip="$(discover_ip "$name" 2>/dev/null || echo '-')"
    fi
    printf '%-20s %-10s %-15s %s\n' "$name" "$state" "$ip" "$os"
  done
}

vm_ip() {
  local name="$1"
  discover_ip "$name" || { log_error "could not discover IP for $name"; return 1; }
}

vm_ssh() {
  local name="$1"; shift
  local ip; ip="$(discover_ip "$name")" || return 1
  local user; user="$(default_cloud_user "$(read_meta "$name")")" || user="root"
  exec ssh -o StrictHostKeyChecking=accept-new "${user}@${ip}" "$@"
}

vm_console() {
  exec virsh console "$1"
}

images_list() {
  local dir; dir="$(cloud_dir)"
  [[ -d "$dir" ]] || { log_info "no cached images"; return 0; }
  printf '%-20s %s\n' "OS" "SIZE"
  local f
  for f in "${dir}"/*.qcow2; do
    [[ -f "$f" ]] || continue
    local name; name="$(basename "$f" .qcow2)"
    local size; size="$(du -h "$f" | awk '{print $1}')"
    printf '%-20s %s\n' "$name" "$size"
  done
}

images_pull() {
  ensure_image "$1"
}

images_rm() {
  local os="$1"
  local path="$(cloud_dir)/${os}.qcow2"
  [[ -f "$path" ]] || { log_error "no cached image: $os"; return 1; }

  # Warn if any VM uses this as a backing file.
  local base; base="$(vm_state_base)"
  local d in_use=""
  for d in "${base}"/*/disk0.qcow2; do
    [[ -f "$d" ]] || continue
    local backing
    backing="$(qemu-img info --output=json "$d" 2>/dev/null | grep -o '"backing-filename"[^"]*"[^"]*"' | tail -n1)"
    [[ "$backing" == *"${os}.qcow2"* ]] && in_use+="$(basename "$(dirname "$d")") "
  done
  if [[ -n "$in_use" ]]; then
    log_warn "image $os is the backing file for: $in_use"
    log_warn "deleting would break those VMs on redeploy. Re-run with --force to proceed."
    [[ "${2:-}" == "--force" ]] || return 1
  fi

  rm -f "$path" "${path}.sha256"
  log_info "removed cached image: $os"
}
