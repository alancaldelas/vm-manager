#!/usr/bin/env bats

load helpers

setup() {
  source_lib disk.sh
}

@test "parse_size 2G returns 2147483648" {
  run -0 parse_size 2G
  [[ "$output" == "2147483648" ]]
}

@test "parse_size 2048M returns 2147483648" {
  run -0 parse_size 2048M
  [[ "$output" == "2147483648" ]]
}

@test "parse_size 2048 (bare MiB) returns 2147483648" {
  run -0 parse_size 2048
  [[ "$output" == "2147483648" ]]
}

@test "parse_size 512K returns 524288" {
  run -0 parse_size 512K
  [[ "$output" == "524288" ]]
}

@test "parse_size 1T returns 1099511627776" {
  run -0 parse_size 1T
  [[ "$output" == "1099511627776" ]]
}

@test "parse_size rejects garbage" {
  run parse_size garbage
  [[ "$status" -ne 0 ]]
}

@test "parse_size rejects empty" {
  run parse_size ""
  [[ "$status" -ne 0 ]]
}

@test "size_to_kib 2G returns 2097152" {
  run -0 size_to_kib 2G
  [[ "$output" == "2097152" ]]
}

@test "create_thin_clone produces a qcow2 with the expected backing file" {
  skip_if_no_qemu_img
  local tmpdir; tmpdir="$(mktemp -d)"
  local base="${tmpdir}/base.qcow2"
  local out="${tmpdir}/disk0.qcow2"

  qemu-img create -f qcow2 "$base" 1M >/dev/null
  run -0 create_thin_clone "$base" "$out"

  run -0 qemu-img info --output=json "$out"
  [[ "$output" == *'"backing-filename":'* ]]
  [[ "$output" == *"base.qcow2"* ]]

  rm -rf "$tmpdir"
}

@test "resize_disk grows a qcow2 to requested size" {
  skip_if_no_qemu_img
  local tmpdir; tmpdir="$(mktemp -d)"
  local out="${tmpdir}/data.qcow2"

  qemu-img create -f qcow2 "$out" 10M >/dev/null
  run -0 resize_disk "$out" 50M
  run -0 qemu-img info --output=json "$out"
  [[ "$output" == *'"virtual-size": 52428800'* ]]

  rm -rf "$tmpdir"
}

@test "create_blank_disk creates a qcow2 at requested size" {
  skip_if_no_qemu_img
  local tmpdir; tmpdir="$(mktemp -d)"
  local out="${tmpdir}/blank.qcow2"

  run -0 create_blank_disk "$out" 100M
  run -0 qemu-img info --output=json "$out"
  [[ "$output" == *'"virtual-size": 104857600'* ]]

  rm -rf "$tmpdir"
}
