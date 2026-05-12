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
