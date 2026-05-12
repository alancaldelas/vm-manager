#!/usr/bin/env bats

load helpers

setup() {
  source_lib log.sh
  source_lib console.sh
}

@test "extract_ip_from_console finds IPv4 in console output" {
  local sample=$'cloud-init[1234]: setting up network\nenp1s0: inet 192.168.50.10/24 scope global\nlogin:'
  run -0 extract_ip_from_console <<<"$sample"
  [[ "$output" == "192.168.50.10" ]]
}

@test "extract_ip_from_console fails with no IPv4 in input" {
  local sample="no addresses here"
  run extract_ip_from_console <<<"$sample"
  [[ "$status" -ne 0 ]]
}
