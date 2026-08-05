#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
project_dir="$(cd -- "${script_dir}/.." && pwd)"

# shellcheck source=bin/_log.sh
source "${script_dir}/_log.sh"
# shellcheck source=bin/_capybara-common.sh
source "${script_dir}/_capybara-common.sh"

usage() {
    printf 'Usage: %s <java|js|python|all> [--skip-tests] [capy options]\n' "$(basename -- "$0")"
}

if (( $# == 0 )); then
    log_error 'Missing build target.'
    usage >&2
    exit 2
fi

target=$1
shift

if [[ "${target}" == '-h' || "${target}" == '--help' ]]; then
    usage
    exit 0
fi

case "${target}" in
    java | js | python | all) ;;
    *)
        log_error 'Unknown build target: %s' "${target}"
        usage >&2
        exit 2
        ;;
esac

skip_tests=false
capy_options=()
for argument in "$@"; do
    if [[ "${argument}" == '--skip-tests' ]]; then
        skip_tests=true
    else
        capy_options+=("${argument}")
    fi
done

build_target() {
    local backend=$1
    shift
    local output_dir="${project_dir}/build/generated/${backend}/main"

    log_info 'Building %s sources...' "${backend}"
    ensure_capy_jar

    if java -jar "${capy_jar}" compile-generate "${backend}" \
        --input "${project_dir}/src/main" \
        --output "${output_dir}" \
        --linked-output "${project_dir}/build/linked/main" \
        "$@"; then
        log_success 'Build complete: build/generated/%s/main' "${backend}"
    else
        local status=$?
        log_error '%s build failed (exit code %d).' "${backend}" "${status}"
        return "${status}"
    fi
}

if [[ "${target}" == 'all' ]]; then
    for backend in java js python; do
        build_target "${backend}" "${capy_options[@]}"
    done
    log_success 'All builds complete.'
else
    build_target "${target}" "${capy_options[@]}"
fi

if [[ "${skip_tests}" == true ]]; then
    log_warning 'Tests skipped.'
else
    log_info 'Running tests...'
    if "${script_dir}/test.sh" "${target}" "${capy_options[@]}"; then
        log_success 'Tests complete.'
    else
        status=$?
        log_error 'Tests failed (exit code %d).' "${status}"
        exit "${status}"
    fi
fi
