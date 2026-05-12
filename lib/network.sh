# lib/network.sh - bridge detection and IP discovery. Requires lib/log.sh.

autodetect_bridge() {
  local out names
  out="$(ip -br link show type bridge 2>/dev/null || true)"
  if [[ -z "$out" ]]; then
    log_error "no bridge found on host. Create one (e.g., br0) or pass --bridge."
    return 1
  fi
  names="$(echo "$out" | awk '{print $1}' | sort -u)"
  local count; count="$(echo "$names" | wc -l)"
  if [[ "$count" -gt 1 ]]; then
    log_error "multiple bridges found: $(echo "$names" | tr '\n' ' '). Pass --bridge to choose."
    return 1
  fi
  echo "$names"
}
