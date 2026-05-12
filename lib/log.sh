# lib/log.sh - logging helpers. Sourced by other lib modules and main script.
# All output goes to stderr so stdout remains clean for machine-readable output.

_log_ts() {
  printf '%(%Y-%m-%dT%H:%M:%S)T' -1
}

log_info()  { printf '[vm-manager] %s INFO  %s\n'  "$(_log_ts)" "$*" >&2; }
log_warn()  { printf '[vm-manager] %s WARN  %s\n'  "$(_log_ts)" "$*" >&2; }
log_error() { printf '[vm-manager] %s ERROR %s\n'  "$(_log_ts)" "$*" >&2; }
log_step()  { printf '[vm-manager] %s ==> %s\n'    "$(_log_ts)" "$*" >&2; }
