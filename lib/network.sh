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

# parse_virsh_domifaddr <stdin-text> -> first IPv4 on stdout (no /CIDR)
parse_virsh_domifaddr() {
  echo "$1" | awk '$3 == "ipv4" { sub(/\/.*/, "", $4); print $4; exit }'
}

# discover_ip <name> -> echoes IPv4 if found, exit non-zero if not.
# Tries guest-agent first, falls back to ARP.
discover_ip() {
  local name="$1" out ip
  out="$(virsh domifaddr "$name" --source agent 2>/dev/null || true)"
  ip="$(parse_virsh_domifaddr "$out")"
  if [[ -n "$ip" ]]; then echo "$ip"; return 0; fi

  out="$(virsh domifaddr "$name" --source arp 2>/dev/null || true)"
  ip="$(parse_virsh_domifaddr "$out")"
  if [[ -n "$ip" ]]; then echo "$ip"; return 0; fi

  return 1
}

# wait_for_ip <name> <timeout-seconds> -> echoes IP on success
wait_for_ip() {
  local name="$1" timeout="$2" elapsed=0
  while [[ "$elapsed" -lt "$timeout" ]]; do
    local ip
    if ip="$(discover_ip "$name")"; then
      if ping -c1 -W2 "$ip" >/dev/null 2>&1; then
        echo "$ip"
        return 0
      fi
    fi
    sleep 3
    elapsed=$((elapsed + 3))
  done
  return 1
}
