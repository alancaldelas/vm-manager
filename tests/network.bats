#!/usr/bin/env bats

load helpers

setup() {
  source_lib log.sh
  source_lib network.sh
}

# Stub for `ip` so tests are hermetic. Tests set IP_BR_OUTPUT to control return.
ip() {
  if [[ "$1 $2 $3 $4 $5" == "-br link show type bridge" ]]; then
    echo "$IP_BR_OUTPUT"
  else
    command ip "$@"
  fi
}
export -f ip 2>/dev/null || true

@test "autodetect_bridge returns the only bridge when one exists" {
  export IP_BR_OUTPUT="br0              UP             aa:bb:cc:dd:ee:ff <BROADCAST,MULTICAST,UP,LOWER_UP>"
  run -0 autodetect_bridge
  [[ "$output" == "br0" ]]
}

@test "autodetect_bridge fails when no bridge exists" {
  export IP_BR_OUTPUT=""
  run autodetect_bridge
  [[ "$status" -ne 0 ]]
  [[ "$output" == *"no bridge"* ]]
}

@test "autodetect_bridge fails when multiple bridges exist" {
  export IP_BR_OUTPUT="br0              UP             aa:bb:cc:dd:ee:ff <...>
br1              UP             aa:bb:cc:dd:ee:00 <...>"
  run autodetect_bridge
  [[ "$status" -ne 0 ]]
  [[ "$output" == *"multiple"* ]]
}
