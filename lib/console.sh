# lib/console.sh - serial console scrape with hard timeout. Requires lib/log.sh.

# extract_ip_from_console - reads stdin, prints first non-loopback IPv4.
extract_ip_from_console() {
  local ip
  ip="$(grep -oE 'inet ([0-9]{1,3}\.){3}[0-9]{1,3}' | awk '{print $2}' | grep -v '^127\.' | head -n1)"
  [[ -z "$ip" ]] && return 1
  echo "$ip"
}

# scrape_console <vmname> <seconds>
# Captures up to N seconds of console output to stdout. Best-effort: returns 0 even on timeout.
scrape_console() {
  local name="$1" seconds="$2"
  timeout --foreground "$seconds" virsh console --force "$name" 2>/dev/null || true
}
