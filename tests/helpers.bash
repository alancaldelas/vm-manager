# Common bats helpers. Sourced by every test file.
bats_require_minimum_version 1.5.0

PROJECT_ROOT="$(cd "$(dirname "${BATS_TEST_FILENAME}")/.." && pwd)"

# Source a lib module under test
source_lib() {
  # shellcheck source=/dev/null
  source "${PROJECT_ROOT}/lib/$1"
}

skip_if_no_qemu_img() {
  command -v qemu-img >/dev/null 2>&1 || skip "qemu-img not installed"
}
