#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
project_dir="$(cd -- "${script_dir}/.." && pwd)"

# shellcheck source=bin/_log.sh
source "${script_dir}/_log.sh"
# shellcheck source=bin/_capybara-common.sh
source "${script_dir}/_capybara-common.sh"

log_info 'Compiling Capybara sources...'
ensure_capy_jar

if java -jar "${capy_jar}" compile \
    --input "${project_dir}/src/main" \
    --output "${project_dir}/build/linked/main" \
    "$@"; then
    log_success 'Compilation complete: build/linked/main'
else
    status=$?
    log_error 'Compilation failed (exit code %d).' "${status}"
    exit "${status}"
fi
