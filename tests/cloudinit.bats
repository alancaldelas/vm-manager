#!/usr/bin/env bats

load helpers

setup() {
  source_lib log.sh
  source_lib images.sh
  source_lib cloudinit.sh
}

@test "render_user_data produces expected cloud-config YAML" {
  local tmpkey; tmpkey="$(mktemp)"
  echo "ssh-ed25519 AAAA fake test@host" > "$tmpkey"

  run -0 render_user_data web-1 fedora "$tmpkey"
  rm -f "$tmpkey"

  # Compare with golden fixture
  diff <(echo "$output") "${PROJECT_ROOT}/fixtures/expected-user-data.yaml"
}

@test "render_meta_data includes hostname and instance-id" {
  run -0 render_meta_data web-1 myhost
  [[ "$output" == *"local-hostname: myhost"* ]]
  [[ "$output" == *"instance-id:"* ]]
}

@test "build_seed_iso creates an iso file" {
  command -v genisoimage >/dev/null 2>&1 || skip "genisoimage not installed"
  local tmpkey; tmpkey="$(mktemp)"
  echo "ssh-ed25519 AAAA fake" > "$tmpkey"
  local tmpdir; tmpdir="$(mktemp -d)"
  local iso="${tmpdir}/seed.iso"

  run -0 build_seed_iso web-1 web-1 fedora "$tmpkey" "$iso"
  [[ -f "$iso" ]]
  run -0 file "$iso"
  [[ "$output" == *"ISO 9660"* ]]

  rm -rf "$tmpdir" "$tmpkey"
}

@test "default_cloud_user fedora returns fedora" {
  run -0 default_cloud_user Fedora44
  [[ "$output" == "fedora" ]]
}

@test "default_cloud_user ubuntu returns ubuntu" {
  run -0 default_cloud_user Ubuntu24.04
  [[ "$output" == "ubuntu" ]]
}
