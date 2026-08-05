#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
project_dir="$(cd -- "${script_dir}/.." && pwd)"

# shellcheck source=bin/_log.sh
source "${script_dir}/_log.sh"
# shellcheck source=bin/_capybara-common.sh
source "${script_dir}/_capybara-common.sh"

usage() {
    printf 'Usage: %s <java|js|python|all> [capy options]\n' "$(basename -- "$0")"
}

require_command() {
    local command_name=$1

    if ! command -v "${command_name}" >/dev/null 2>&1; then
        log_error 'Required command is not available: %s' "${command_name}"
        return 1
    fi
}

if (( $# == 0 )); then
    log_error 'Missing test target.'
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
        log_error 'Unknown test target: %s' "${target}"
        usage >&2
        exit 2
        ;;
esac

test_target() {
    local backend=$1
    shift
    local generated_dir="${project_dir}/build/generated/${backend}/test"
    local results_dir="${project_dir}/build/test/${backend}"

    log_info 'Compiling Capybara tests for %s...' "${backend}"
    ensure_capy_jar

    if java -jar "${capy_jar}" compile-generate "${backend}" \
        --compile-tests \
        --input "${project_dir}/src/main" \
        --output "${project_dir}/build/generated/${backend}/test-main" \
        --linked-output "${project_dir}/build/linked/test" \
        --test-input "${project_dir}/src/test" \
        --test-output "${generated_dir}" \
        "$@"; then
        log_success 'Test compilation complete: build/generated/%s/test' "${backend}"
    else
        local status=$?
        log_error '%s test compilation failed (exit code %d).' "${backend}" "${status}"
        return "${status}"
    fi

    if [[ "${results_dir}" != "${project_dir}/build/test/${backend}" ]]; then
        log_error 'Refusing to replace an unsafe test results directory: %s' "${results_dir}"
        return 1
    fi
    rm -rf -- "${results_dir}"
    mkdir -p -- "${results_dir}"

    log_info 'Running Capybara tests for %s...' "${backend}"
    if "run_${backend}_tests" "${generated_dir}" "${results_dir}"; then
        log_success 'Tests passed: build/test/%s' "${backend}"
    else
        local status=$?
        log_error '%s tests failed (exit code %d). Results: build/test/%s' \
            "${backend}" "${status}" "${backend}"
        return "${status}"
    fi
}

run_java_tests() {
    local generated_dir=$1
    local results_dir=$2
    local generated_main_dir="${project_dir}/build/generated/java/test-main"
    local classes_dir="${project_dir}/build/classes/java/test"
    local -a sources=()

    require_command javac || return $?
    require_command java || return $?

    while IFS= read -r -d '' source_file; do
        sources+=("${source_file}")
    done < <(find "${generated_dir}" -type f -name '*.java' -print0)
    while IFS= read -r -d '' source_file; do
        sources+=("${source_file}")
    done < <(find "${generated_main_dir}" -type f -name '*.java' -print0)

    if (( ${#sources[@]} == 0 )); then
        log_error 'No generated Java test sources found under %s' "${generated_dir}"
        return 1
    fi
    if [[ "${classes_dir}" != "${project_dir}/build/classes/java/test" ]]; then
        log_error 'Refusing to replace an unsafe test classes directory: %s' "${classes_dir}"
        return 1
    fi
    rm -rf -- "${classes_dir}"
    mkdir -p -- "${classes_dir}"

    javac -cp "${capy_jar}" -d "${classes_dir}" "${sources[@]}" &&
        java -cp "${classes_dir}:${capy_jar}" dev.capylang.test.TestRunner \
            --output-dir "${results_dir}" \
            --report-type ADOC \
            --log TC
}

run_js_tests() {
    local generated_dir=$1
    local results_dir=$2

    require_command node || return $?
    node "${script_dir}/_test-runner.js" "${generated_dir}" "${results_dir}"
}

run_python_tests() {
    local generated_dir=$1
    local results_dir=$2

    require_command python3 || return $?
    python3 "${script_dir}/_test-runner.py" "${generated_dir}" "${results_dir}"
}

if [[ "${target}" == 'all' ]]; then
    test_status=0
    for backend in java js python; do
        if test_target "${backend}" "$@"; then
            :
        else
            test_status=$?
        fi
    done
    if (( test_status == 0 )); then
        log_success 'All tests passed.'
    fi
    exit "${test_status}"
else
    test_target "${target}" "$@"
fi
