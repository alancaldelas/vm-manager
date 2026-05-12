# lib/xml.sh - libvirt domain XML builders. Requires lib/log.sh and lib/disk.sh sourced first.
#
# build_domain_xml takes flags and prints a complete <domain> document to stdout.
# Additional disks (data disks) and NICs are added by repeating --data-disk and --nic-bridge.
# Optional UEFI/launchSecurity/hugepages handled by their respective flags.

_gen_uuid() {
  if [[ -n "${VM_MANAGER_UUID_FN:-}" ]]; then
    "$VM_MANAGER_UUID_FN"
  else
    cat /proc/sys/kernel/random/uuid
  fi
}

build_domain_xml() {
  local name cpus memory_in root_disk seed_iso
  local machine="q35" cpu_mode="host-passthrough"
  local firmware="bios" launch_sec="" hugepages="false"
  local -a data_disks=() bridges=()

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --name)           name="$2"; shift 2 ;;
      --cpus)           cpus="$2"; shift 2 ;;
      --memory)         memory_in="$2"; shift 2 ;;
      --root-disk)      root_disk="$2"; shift 2 ;;
      --seed-iso)       seed_iso="$2"; shift 2 ;;
      --data-disk)      data_disks+=("$2"); shift 2 ;;
      --nic-bridge)     bridges+=("$2"); shift 2 ;;
      --machine)        machine="$2"; shift 2 ;;
      --cpu-mode)       cpu_mode="$2"; shift 2 ;;
      --firmware)       firmware="$2"; shift 2 ;;
      --launch-security) launch_sec="$2"; shift 2 ;;
      --hugepages)      hugepages="true"; shift ;;
      *) log_error "build_domain_xml: unknown flag $1"; return 1 ;;
    esac
  done

  local memory_kib; memory_kib="$(size_to_kib "$memory_in")"
  local uuid; uuid="$(_gen_uuid)"

  printf "<domain type='kvm'>\n"
  printf "  <name>%s</name>\n" "$name"
  printf "  <uuid>%s</uuid>\n" "$uuid"
  printf "  <memory unit='KiB'>%s</memory>\n" "$memory_kib"
  printf "  <currentMemory unit='KiB'>%s</currentMemory>\n" "$memory_kib"
  printf "  <vcpu placement='static'>%s</vcpu>\n" "$cpus"

  _xml_os "$machine" "$firmware" "$name"
  _xml_features
  printf "  <cpu mode='%s' check='none' migratable='on'/>\n" "$cpu_mode"
  _xml_clock
  _xml_devices "$root_disk" "$seed_iso" data_disks bridges

  [[ -n "$launch_sec" ]] && _xml_launch_security "$launch_sec"
  [[ "$hugepages" == "true" ]] && printf "  <memoryBacking>\n    <hugepages/>\n  </memoryBacking>\n"

  printf "</domain>\n"
}

_xml_os() {
  local machine="$1" firmware="$2" name="$3"
  case "$firmware" in
    bios)
      printf "  <os>\n"
      printf "    <type arch='x86_64' machine='%s'>hvm</type>\n" "$machine"
      printf "    <boot dev='hd'/>\n"
      printf "  </os>\n"
      ;;
    uefi|uefi-secure)
      local secure="no"
      [[ "$firmware" == "uefi-secure" ]] && secure="yes"
      printf "  <os firmware='efi'>\n"
      printf "    <type arch='x86_64' machine='%s'>hvm</type>\n" "$machine"
      printf "    <firmware>\n"
      printf "      <feature enabled='no' name='enrolled-keys'/>\n"
      printf "      <feature enabled='%s' name='secure-boot'/>\n" "$secure"
      printf "    </firmware>\n"
      printf "    <loader readonly='yes' secure='%s' type='pflash'/>\n" "$secure"
      printf "    <nvram template='/usr/share/edk2/ovmf/OVMF_VARS.fd'>/var/lib/libvirt/qemu/nvram/%s_VARS.fd</nvram>\n" "$name"
      printf "    <boot dev='hd'/>\n"
      printf "  </os>\n"
      ;;
    *) log_error "unknown firmware: $firmware"; return 1 ;;
  esac
}

_xml_features() {
  printf "  <features>\n    <acpi/>\n    <apic/>\n  </features>\n"
}

_xml_clock() {
  cat <<'EOF'
  <clock offset='utc'>
    <timer name='rtc' tickpolicy='catchup'/>
    <timer name='pit' tickpolicy='delay'/>
    <timer name='hpet' present='no'/>
  </clock>
EOF
}

_xml_devices() {
  local root_disk="$1" seed_iso="$2"
  local -n _data_disks_ref="$3"
  local -n _bridges_ref="$4"

  printf "  <devices>\n"
  printf "    <emulator>/usr/bin/qemu-system-x86_64</emulator>\n"

  # Root disk
  _xml_disk_qcow2 "$root_disk" "vda"

  # Data disks - vdb, vdc, ..., vdz. Cap at 25 since vd{ would be invalid.
  if [[ "${#_data_disks_ref[@]}" -gt 25 ]]; then
    log_error "too many data disks (${#_data_disks_ref[@]}); max 25 (vdb..vdz)"
    return 1
  fi
  local i=1
  for d in "${_data_disks_ref[@]:-}"; do
    [[ -z "$d" ]] && continue
    local dev_letter; dev_letter=$(printf "\\$(printf '%03o' $((97 + i)))")
    _xml_disk_qcow2 "$d" "vd${dev_letter}"
    i=$((i + 1))
  done

  # Seed ISO as cdrom
  printf "    <disk type='file' device='cdrom'>\n"
  printf "      <driver name='qemu' type='raw'/>\n"
  printf "      <source file='%s'/>\n" "$seed_iso"
  printf "      <target dev='sda' bus='sata'/>\n"
  printf "      <readonly/>\n"
  printf "    </disk>\n"

  # NICs
  for br in "${_bridges_ref[@]:-}"; do
    [[ -z "$br" ]] && continue
    printf "    <interface type='bridge'>\n"
    printf "      <source bridge='%s'/>\n" "$br"
    printf "      <model type='virtio'/>\n"
    printf "    </interface>\n"
  done

  # Console / serial / channel / rng / graphics
  cat <<'EOF'
    <serial type='pty'>
      <target type='isa-serial' port='0'/>
    </serial>
    <console type='pty'>
      <target type='serial' port='0'/>
    </console>
    <channel type='unix'>
      <target type='virtio' name='org.qemu.guest_agent.0'/>
    </channel>
    <rng model='virtio'>
      <backend model='random'>/dev/urandom</backend>
    </rng>
    <graphics type='none'/>
EOF
  printf "  </devices>\n"
}

_xml_disk_qcow2() {
  local path="$1" dev="$2"
  printf "    <disk type='file' device='disk'>\n"
  printf "      <driver name='qemu' type='qcow2'/>\n"
  printf "      <source file='%s'/>\n" "$path"
  printf "      <target dev='%s' bus='virtio'/>\n" "$dev"
  printf "    </disk>\n"
}

_xml_launch_security() {
  local type="$1"
  case "$type" in
    sev)
      printf "  <launchSecurity type='sev'>\n"
      printf "    <cbitpos>51</cbitpos>\n"
      printf "    <reducedPhysBits>1</reducedPhysBits>\n"
      printf "    <policy>0x0003</policy>\n"
      printf "  </launchSecurity>\n"
      ;;
    sev-es)
      printf "  <launchSecurity type='sev'>\n"
      printf "    <cbitpos>51</cbitpos>\n"
      printf "    <reducedPhysBits>1</reducedPhysBits>\n"
      printf "    <policy>0x0007</policy>\n"
      printf "  </launchSecurity>\n"
      ;;
    sev-snp)
      printf "  <launchSecurity type='sev-snp'>\n"
      printf "    <policy>0x30000</policy>\n"
      printf "  </launchSecurity>\n"
      ;;
    tdx)
      printf "  <launchSecurity type='tdx'/>\n"
      ;;
    *) log_error "unknown launch-security type: $type"; return 1 ;;
  esac
}
