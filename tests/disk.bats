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
