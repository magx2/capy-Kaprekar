#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
project_dir="$(cd -- "${script_dir}/.." && pwd)"
build_dir="${project_dir}/build"

# shellcheck source=bin/_log.sh
source "${script_dir}/_log.sh"

if [[ "${project_dir}" == '/' || "${build_dir}" != "${project_dir}/build" ]]; then
    log_error 'Refusing to clean an unsafe path: %s' "${build_dir}"
    exit 1
fi

if [[ ! -e "${build_dir}" && ! -L "${build_dir}" ]]; then
    log_success 'Build directory is already clean.'
    exit 0
fi

log_info 'Cleaning build outputs...'

if rm -rf -- "${build_dir}"; then
    log_success 'Clean complete.'
else
    status=$?
    log_error 'Clean failed (exit code %d).' "${status}"
    exit "${status}"
fi
