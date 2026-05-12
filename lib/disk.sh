# lib/disk.sh - disk size parsing and qcow2 operations.

# parse_size <input> -> bytes
# Accepts: 2G, 2048M, 2048 (bare = MiB), 1T, 512K. Case insensitive.
parse_size() {
  local input="${1:-}"
  [[ -z "$input" ]] && return 1
  local num suffix
  if [[ "$input" =~ ^([0-9]+)([KMGTkmgt]?)$ ]]; then
    num="${BASH_REMATCH[1]}"
    suffix="${BASH_REMATCH[2],,}"
  else
    return 1
  fi
  case "$suffix" in
    "")  echo $(( num * 1024 * 1024 )) ;;
    k)   echo $(( num * 1024 )) ;;
    m)   echo $(( num * 1024 * 1024 )) ;;
    g)   echo $(( num * 1024 * 1024 * 1024 )) ;;
    t)   echo $(( num * 1024 * 1024 * 1024 * 1024 )) ;;
  esac
}

# size_to_kib <input> -> KiB (for libvirt XML <memory> elements)
size_to_kib() {
  local bytes
  bytes="$(parse_size "$1")" || return 1
  echo $(( bytes / 1024 ))
}
