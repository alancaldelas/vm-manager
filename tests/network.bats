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

# Stub virsh for testing
virsh() {
  if [[ "$1 $2 $3" == "domifaddr foo --source" ]]; then
    case "$4" in
      agent) echo "$VIRSH_AGENT_OUTPUT" ;;
      arp)   echo "$VIRSH_ARP_OUTPUT" ;;
    esac
  fi
}
export -f virsh 2>/dev/null || true

@test "parse_virsh_domifaddr extracts IPv4" {
  local input=" Name       MAC address          Protocol     Address
-------------------------------------------------------------------------------
 enp1s0     52:54:00:aa:bb:cc    ipv4         192.168.1.42/24"
  run -0 parse_virsh_domifaddr "$input"
  [[ "$output" == "192.168.1.42" ]]
}

@test "parse_virsh_domifaddr returns nothing when no IPv4 row" {
  local input=" Name       MAC address          Protocol     Address
-------------------------------------------------------------------------------"
  run parse_virsh_domifaddr "$input"
  [[ -z "$output" ]]
}

@test "discover_ip prefers agent over arp" {
  export VIRSH_AGENT_OUTPUT=" Name       MAC address          Protocol     Address
-------------------------------------------------------------------------------
 enp1s0     52:54:00:aa:bb:cc    ipv4         10.0.0.5/24"
  export VIRSH_ARP_OUTPUT=" Name       MAC address          Protocol     Address
-------------------------------------------------------------------------------
 enp1s0     52:54:00:aa:bb:cc    ipv4         10.0.0.99/24"
  run -0 discover_ip foo
  [[ "$output" == "10.0.0.5" ]]
}

@test "discover_ip falls back to arp when agent empty" {
  export VIRSH_AGENT_OUTPUT=""
  export VIRSH_ARP_OUTPUT=" Name       MAC address          Protocol     Address
-------------------------------------------------------------------------------
 enp1s0     52:54:00:aa:bb:cc    ipv4         10.0.0.99/24"
  run -0 discover_ip foo
  [[ "$output" == "10.0.0.99" ]]
}
