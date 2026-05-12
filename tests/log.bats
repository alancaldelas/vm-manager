#!/usr/bin/env bats

load helpers

setup() {
  source_lib log.sh
}

@test "log_info writes to stderr with [vm-manager] prefix" {
  run -0 bash -c "source ${PROJECT_ROOT}/lib/log.sh; log_info 'hello' 2>&1 1>/dev/null"
  [[ "$output" == *"[vm-manager]"* ]]
  [[ "$output" == *"hello"* ]]
}

@test "log_error writes ERROR level to stderr" {
  run -0 bash -c "source ${PROJECT_ROOT}/lib/log.sh; log_error 'boom' 2>&1 1>/dev/null"
  [[ "$output" == *"ERROR"* ]]
  [[ "$output" == *"boom"* ]]
}

@test "log_info goes to stderr, not stdout" {
  run -0 bash -c "source ${PROJECT_ROOT}/lib/log.sh; log_info 'silent' 2>/dev/null"
  [[ -z "$output" ]]
}

@test "log_step prints with a leading marker" {
  run -0 bash -c "source ${PROJECT_ROOT}/lib/log.sh; log_step 'doing things' 2>&1 1>/dev/null"
  [[ "$output" == *"==>"* ]]
  [[ "$output" == *"doing things"* ]]
}
