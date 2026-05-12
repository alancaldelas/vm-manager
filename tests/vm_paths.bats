#!/usr/bin/env bats

load helpers

setup() {
  source_lib log.sh
  source_lib vm.sh
}

@test "vm_state_dir uses default base path" {
  unset VM_MANAGER_STATE_BASE
  run -0 vm_state_dir foo
  [[ "$output" == "/var/lib/libvirt/images/vm-manager/foo" ]]
}

@test "vm_state_dir honors override" {
  export VM_MANAGER_STATE_BASE="/tmp/vmm-test"
  run -0 vm_state_dir foo
  [[ "$output" == "/tmp/vmm-test/foo" ]]
}

@test "write_meta and read_meta roundtrip" {
  export VM_MANAGER_STATE_BASE="$(mktemp -d)"
  mkdir -p "$(vm_state_dir foo)"
  run -0 write_meta foo Fedora44
  run -0 read_meta foo
  [[ "$output" == "Fedora44" ]]
  rm -rf "$VM_MANAGER_STATE_BASE"
}

@test "validate_vm_name accepts safe names" {
  run -0 validate_vm_name foo
  run -0 validate_vm_name web-1
  run -0 validate_vm_name node.example
  run -0 validate_vm_name k8s_worker
}

@test "validate_vm_name rejects path traversal" {
  run validate_vm_name "../../etc"
  [[ "$status" -ne 0 ]]
  run validate_vm_name "foo/bar"
  [[ "$status" -ne 0 ]]
  run validate_vm_name ".hidden"
  [[ "$status" -ne 0 ]]
}

@test "validate_vm_name rejects shell metacharacters" {
  run validate_vm_name 'foo;rm -rf'
  [[ "$status" -ne 0 ]]
  run validate_vm_name 'foo$bar'
  [[ "$status" -ne 0 ]]
  run validate_vm_name ''
  [[ "$status" -ne 0 ]]
}

@test "vm_state_dir rejects invalid name" {
  run vm_state_dir "../../etc"
  [[ "$status" -ne 0 ]]
}
