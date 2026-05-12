#!/usr/bin/env bats

load helpers

setup() {
  source_lib log.sh
  source_lib disk.sh
  source_lib xml.sh
}

# Helper for stable UUID in tests.
fixed_uuid() { echo "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"; }

@test "build_domain_xml produces expected basic XML" {
  export VM_MANAGER_UUID_FN=fixed_uuid
  export -f fixed_uuid

  run -0 build_domain_xml \
    --name web-1 \
    --cpus 2 \
    --memory 2G \
    --root-disk /var/lib/libvirt/images/vm-manager/web-1/disk0.qcow2 \
    --seed-iso /var/lib/libvirt/images/vm-manager/web-1/seed.iso \
    --nic-bridge br0

  diff <(echo "$output") "${PROJECT_ROOT}/fixtures/expected-domain-basic.xml"
}

@test "build_domain_xml output validates as XML" {
  command -v xmllint >/dev/null 2>&1 || skip "xmllint not installed"
  export VM_MANAGER_UUID_FN=fixed_uuid
  export -f fixed_uuid

  run -0 build_domain_xml \
    --name web-1 --cpus 2 --memory 2G \
    --root-disk /tmp/disk0.qcow2 --seed-iso /tmp/seed.iso \
    --nic-bridge br0
  echo "$output" | xmllint --noout -
}

@test "build_domain_xml with UEFI + SEV matches fixture" {
  export VM_MANAGER_UUID_FN=fixed_uuid
  export -f fixed_uuid

  run -0 build_domain_xml \
    --name secure-1 --cpus 4 --memory 4G \
    --root-disk /tmp/disk0.qcow2 --seed-iso /tmp/seed.iso \
    --nic-bridge br0 \
    --firmware uefi \
    --launch-security sev

  diff <(echo "$output") "${PROJECT_ROOT}/fixtures/expected-domain-uefi-sev.xml"
}

@test "build_domain_xml with multiple data disks adds vdb, vdc" {
  export VM_MANAGER_UUID_FN=fixed_uuid
  export -f fixed_uuid

  run -0 build_domain_xml \
    --name multi-1 --cpus 2 --memory 2G \
    --root-disk /tmp/d0.qcow2 --seed-iso /tmp/seed.iso \
    --data-disk /tmp/d1.qcow2 --data-disk /tmp/d2.qcow2 \
    --nic-bridge br0

  [[ "$output" == *"dev='vda'"* ]]
  [[ "$output" == *"dev='vdb'"* ]]
  [[ "$output" == *"dev='vdc'"* ]]
}
