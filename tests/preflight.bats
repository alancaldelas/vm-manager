#!/usr/bin/env bats

load helpers

setup() {
  source_lib log.sh
  source_lib preflight.sh
}

@test "require_cmd succeeds for present command" {
  run -0 require_cmd bash
}

@test "require_cmd fails with clear message for missing command" {
  run require_cmd definitely_not_a_real_cmd_xyz
  [[ "$status" -ne 0 ]]
  [[ "$output" == *"definitely_not_a_real_cmd_xyz"* ]]
}

@test "require_ssh_key fails when path is missing" {
  run require_ssh_key /tmp/this/path/does/not/exist.pub
  [[ "$status" -ne 0 ]]
}

@test "require_ssh_key succeeds for readable file" {
  local tmpfile; tmpfile="$(mktemp)"
  echo "ssh-ed25519 AAAA fake" > "$tmpfile"
  run -0 require_ssh_key "$tmpfile"
  rm -f "$tmpfile"
}
