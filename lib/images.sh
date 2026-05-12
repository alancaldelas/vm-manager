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

# Default cache directory (overridable via VM_MANAGER_CLOUD_DIR env var, used in tests).
cloud_dir() { echo "${VM_MANAGER_CLOUD_DIR:-/var/lib/libvirt/images/cloud}"; }

verify_sha256() {
  local path="$1" expected="$2" actual
  actual="$(sha256sum "$path" | awk '{print $1}')"
  if [[ "$actual" != "$expected" ]]; then
    log_error "sha256 mismatch for $path (expected $expected, got $actual)"
    return 1
  fi
}

# resolve_image <os> -> echoes "url|filename|sha256"
# Returns 1 on unsupported OS.
resolve_image() {
  local os="$1" parsed family version
  parsed="$(parse_os "$os")" || return 1
  family="${parsed% *}"
  version="${parsed#* }"

  local tmp; tmp="$(mktemp)"
  trap "rm -f '$tmp'" RETURN

  case "$family" in
    fedora)
      local base="https://download.fedoraproject.org/pub/fedora/linux/releases/${version}/Cloud/x86_64/images"
      local checksum_url="${base}/Fedora-Cloud-${version}-x86_64-CHECKSUM"
      curl -fsSL "$checksum_url" -o "$tmp" || { log_error "fetch failed: $checksum_url"; return 1; }
      local pair filename hash
      pair="$(extract_fedora_image_from_checksum "$tmp")" || { log_error "no Base-Generic qcow2 in $checksum_url"; return 1; }
      filename="${pair% *}"
      hash="${pair##* }"
      echo "${base}/${filename}|${filename}|${hash}"
      ;;
    ubuntu)
      local codename; codename="$(ubuntu_codename "$version")" || return 1
      local base="https://cloud-images.ubuntu.com/releases/${codename}/release"
      local filename="ubuntu-${version}-server-cloudimg-amd64.img"
      curl -fsSL "${base}/SHA256SUMS" -o "$tmp" || { log_error "fetch failed: ${base}/SHA256SUMS"; return 1; }
      local hash; hash="$(extract_ubuntu_sha "$tmp" "$filename")"
      [[ -z "$hash" ]] && { log_error "no $filename in SHA256SUMS"; return 1; }
      echo "${base}/${filename}|${filename}|${hash}"
      ;;
    *)
      return 1 ;;
  esac
}

# ensure_image <os> -> echoes local path; downloads + verifies if missing.
ensure_image() {
  local os="$1" cache_dir; cache_dir="$(cloud_dir)"
  local local_path="${cache_dir}/${os}.qcow2"
  local hash_path="${local_path}.sha256"

  if [[ -f "$local_path" && -f "$hash_path" ]]; then
    local known_hash; known_hash="$(<"$hash_path")"
    if verify_sha256 "$local_path" "$known_hash" >/dev/null 2>&1; then
      echo "$local_path"
      return 0
    fi
    log_warn "cached image $local_path failed checksum, re-downloading"
  fi

  mkdir -p "$cache_dir"
  local triple url filename hash
  triple="$(resolve_image "$os")" || return 1
  url="${triple%%|*}"
  filename="$(echo "$triple" | cut -d'|' -f2)"
  hash="${triple##*|}"

  local tmp="${local_path}.partial"
  log_step "downloading $os from $url"
  curl -fL --progress-bar "$url" -o "$tmp" || { rm -f "$tmp"; return 1; }
  verify_sha256 "$tmp" "$hash" || { rm -f "$tmp"; return 1; }
  mv "$tmp" "$local_path"
  echo "$hash" > "$hash_path"
  echo "$local_path"
}
