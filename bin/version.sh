#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
project_dir="$(cd -- "${script_dir}/.." && pwd)"

# shellcheck source=bin/_log.sh
source "${script_dir}/_log.sh"
# shellcheck source=bin/_capybara-common.sh
source "${script_dir}/_capybara-common.sh"

log_info 'Checking Capybara compiler version...'
ensure_capy_jar

if java -jar "${capy_jar}" --version; then
    log_success 'Version check complete.'
else
    status=$?
    log_error 'Version check failed (exit code %d).' "${status}"
    exit "${status}"
fi
