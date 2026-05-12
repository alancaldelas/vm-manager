#!/usr/bin/env bash
# lib/images.sh - OS image resolution, download, checksum cache.
# Requires lib/log.sh sourced first.

# parse_os <input> -> "family version" (e.g., "fedora 44" or "ubuntu 24.04")
parse_os() {
  local input="${1:-}"
  [[ -z "$input" ]] && return 1
  local lower="${input,,}"
  case "$lower" in
    fedora[0-9]*) echo "fedora ${lower#fedora}" ;;
    ubuntu[0-9]*) echo "ubuntu ${lower#ubuntu}" ;;
    *) log_error "unknown OS: $input (supported: FedoraNN, UbuntuNN.NN)"; return 1 ;;
  esac
}

# ubuntu_codename <version> -> codename
ubuntu_codename() {
  case "$1" in
    24.04) echo "noble" ;;
    22.04) echo "jammy" ;;
    20.04) echo "focal" ;;
    *) log_error "unknown Ubuntu version: $1"; return 1 ;;
  esac
}

# extract_fedora_image_from_checksum <path-to-CHECKSUM>
# Outputs: "<filename> <sha256>" for the Base-Generic qcow2.
extract_fedora_image_from_checksum() {
  local path="$1" line
  line="$(grep -E 'SHA256 \(Fedora-Cloud-Base-Generic-[0-9]+-[0-9.]+\.x86_64\.qcow2\) = ' "$path" | head -n1)" || return 1
  [[ -z "$line" ]] && return 1
  # Format: SHA256 (FILENAME) = HASH
  local filename hash
  filename="${line#SHA256 (}"
  filename="${filename%%)*}"
  hash="${line##* = }"
  echo "$filename $hash"
}

# extract_ubuntu_sha <path-to-SHA256SUMS> <filename>
extract_ubuntu_sha() {
  local path="$1" filename="$2"
  awk -v f="$filename" '$2 == "*"f { print $1; exit }' "$path"
}
