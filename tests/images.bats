#!/usr/bin/env bats

load helpers

setup() {
  source_lib log.sh
  source_lib images.sh
}

@test "parse_os Fedora44 returns family=fedora version=44" {
  run -0 parse_os Fedora44
  [[ "$output" == "fedora 44" ]]
}

@test "parse_os fedora44 (lowercase) works" {
  run -0 parse_os fedora44
  [[ "$output" == "fedora 44" ]]
}

@test "parse_os Ubuntu24.04 returns family=ubuntu version=24.04" {
  run -0 parse_os Ubuntu24.04
  [[ "$output" == "ubuntu 24.04" ]]
}

@test "parse_os rejects unknown family" {
  run parse_os Debian12
  [[ "$status" -ne 0 ]]
}

@test "ubuntu_codename maps 24.04 to noble" {
  run -0 ubuntu_codename 24.04
  [[ "$output" == "noble" ]]
}

@test "ubuntu_codename maps 22.04 to jammy" {
  run -0 ubuntu_codename 22.04
  [[ "$output" == "jammy" ]]
}

@test "ubuntu_codename maps 20.04 to focal" {
  run -0 ubuntu_codename 20.04
  [[ "$output" == "focal" ]]
}

@test "ubuntu_codename rejects unknown version" {
  run ubuntu_codename 99.99
  [[ "$status" -ne 0 ]]
}

@test "extract_fedora_image_from_checksum picks the Base-Generic qcow2 line" {
  run -0 extract_fedora_image_from_checksum "${PROJECT_ROOT}/fixtures/fedora-checksum-sample.txt"
  [[ "$output" == "Fedora-Cloud-Base-Generic-44-1.5.x86_64.qcow2 1111111111111111111111111111111111111111111111111111111111111111" ]]
}

@test "extract_ubuntu_sha picks the amd64.img line" {
  run -0 extract_ubuntu_sha "${PROJECT_ROOT}/fixtures/ubuntu-sha256sums-sample.txt" ubuntu-24.04-server-cloudimg-amd64.img
  [[ "$output" == "abcdef1234567890abcdef1234567890abcdef1234567890abcdef1234567890" ]]
}

@test "verify_sha256 succeeds for matching hash" {
  local tmp; tmp="$(mktemp)"
  echo "hello" > "$tmp"
  # sha256 of "hello\n" is:
  local hash="5891b5b522d5df086d0ff0b110fbd9d21bb4fc7163af34d08286a2e846f6be03"
  run -0 verify_sha256 "$tmp" "$hash"
  rm -f "$tmp"
}

@test "verify_sha256 fails for mismatching hash" {
  local tmp; tmp="$(mktemp)"
  echo "hello" > "$tmp"
  run verify_sha256 "$tmp" "0000000000000000000000000000000000000000000000000000000000000000"
  [[ "$status" -ne 0 ]]
  rm -f "$tmp"
}
