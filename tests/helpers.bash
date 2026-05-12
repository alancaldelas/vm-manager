# Common bats helpers. Sourced by every test file.
bats_require_minimum_version 1.5.0

PROJECT_ROOT="$(cd "$(dirname "${BATS_TEST_FILENAME}")/.." && pwd)"

# Source a lib module under test
source_lib() {
  # shellcheck source=/dev/null
  source "${PROJECT_ROOT}/lib/$1"
}
