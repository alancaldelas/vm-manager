# lib/vm.sh - top-level VM orchestration. Requires log, disk, images, cloudinit, xml,
# network, console modules sourced first.

vm_state_base() {
  echo "${VM_MANAGER_STATE_BASE:-/var/lib/libvirt/images/vm-manager}"
}

vm_state_dir() {
  printf '%s/%s\n' "$(vm_state_base)" "$1"
}

vm_lock() {
  # Acquire lockfile for the named VM, run callback, release.
  local name="$1"; shift
  local dir; dir="$(vm_state_dir "$name")"
  mkdir -p "$dir"
  exec 9>"${dir}/.lock"
  flock -x 9
  "$@"
  local rc=$?
  flock -u 9
  return "$rc"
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
