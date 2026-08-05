#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
project_dir="$(cd -- "${script_dir}/.." && pwd)"

# shellcheck source=bin/_log.sh
source "${script_dir}/_log.sh"
# shellcheck source=bin/_capybara-common.sh
source "${script_dir}/_capybara-common.sh"

usage() {
    printf 'Usage: %s <java|js|python|all> [program arguments]\n' "$(basename -- "$0")"
}

require_command() {
    local command_name=$1

    if ! command -v "${command_name}" >/dev/null 2>&1; then
        log_error 'Required command is not available: %s' "${command_name}"
        return 1
    fi
}

run_java() {
    local generated_dir="${project_dir}/build/generated/java/main"
    local classes_dir="${project_dir}/build/classes/java/main"
    local libs_dir="${project_dir}/build/libs"
    local application_jar
    local manifest_file
    local package_name
    local class_name
    local main_class
    local status
    local -a java_sources=()
    local -a main_sources=()

    application_jar="${libs_dir}/$(basename -- "${project_dir}").jar"

    require_command javac
    require_command jar
    require_command java

    while IFS= read -r -d '' source_file; do
        java_sources+=("${source_file}")
        if grep -Eq 'public static([^()]*)void main\(java[.]lang[.]String([.][.][.]|\[\])' "${source_file}"; then
            main_sources+=("${source_file}")
        fi
    done < <(find "${generated_dir}" -type f -name '*.java' -print0)

    if (( ${#java_sources[@]} == 0 )); then
        log_error 'No generated Java sources found under %s' "${generated_dir}"
        return 1
    fi
    if (( ${#main_sources[@]} != 1 )); then
        log_error 'Expected one generated Java entry point, found %d.' "${#main_sources[@]}"
        return 1
    fi

    package_name="$(sed -nE 's/^package[[:space:]]+([^;]+);/\1/p' "${main_sources[0]}")"
    class_name="$(basename -- "${main_sources[0]}" .java)"
    main_class="${class_name}"
    if [[ -n "${package_name}" ]]; then
        main_class="${package_name}.${class_name}"
    fi

    if [[ "${classes_dir}" != "${project_dir}/build/classes/java/main" ]]; then
        log_error 'Refusing to replace an unsafe classes directory: %s' "${classes_dir}"
        return 1
    fi

    log_info 'Compiling generated Java sources...'
    rm -rf -- "${classes_dir}"
    mkdir -p -- "${classes_dir}" "${libs_dir}"

    if javac -cp "${capy_jar}" -d "${classes_dir}" "${java_sources[@]}"; then
        log_success 'Java classes compiled: build/classes/java/main'
    else
        status=$?
        log_error 'Java compilation failed (exit code %d).' "${status}"
        return "${status}"
    fi

    manifest_file="$(mktemp "${libs_dir}/.manifest.XXXXXX")"
    if printf 'Manifest-Version: 1.0\nMain-Class: %s\nClass-Path: ../tools/capy.jar\n\n' \
        "${main_class}" > "${manifest_file}" &&
        jar --create --file "${application_jar}" --manifest "${manifest_file}" -C "${classes_dir}" .; then
        rm -f -- "${manifest_file}"
        log_success 'Application JAR created: build/libs/%s' "$(basename -- "${application_jar}")"
    else
        status=$?
        rm -f -- "${manifest_file}"
        log_error 'JAR packaging failed (exit code %d).' "${status}"
        return "${status}"
    fi

    log_info 'Running Java program...'
    if java -jar "${application_jar}" "$@"; then
        log_success 'Java program completed.'
    else
        status=$?
        log_error 'Java program failed (exit code %d).' "${status}"
        return "${status}"
    fi
}

run_js() {
    local generated_dir="${project_dir}/build/generated/js/main"
    local status
    local -a main_sources=()

    require_command node

    while IFS= read -r -d '' source_file; do
        if grep -Eq '"main"[[:space:]]*:[[:space:]]*main' "${source_file}"; then
            main_sources+=("${source_file}")
        fi
    done < <(find "${generated_dir}" -type f -name '*.js' -print0)

    if (( ${#main_sources[@]} != 1 )); then
        log_error 'Expected one generated JavaScript entry point, found %d.' "${#main_sources[@]}"
        return 1
    fi

    log_info 'Running JavaScript program...'
    # The single-quoted text is JavaScript and must not be expanded by Bash.
    # shellcheck disable=SC2016
    if node -e '
const path = require("path");
const generatedRoot = process.argv[1];
const entryFile = process.argv[2];
const programArgs = process.argv.slice(3);
const runtime = require(path.join(generatedRoot, "capy/test/CapyTestRuntime.js"));
const application = require(path.resolve(entryFile));
const program = runtime.__capy_unsafe_run(application.main(programArgs));
const type = String(program && program.__type || "");
if (type.endsWith("Failed")) {
    let exitCode = program.exit_code ?? program.exitCode ?? 1;
    if (exitCode && typeof exitCode === "object") exitCode = exitCode.value ?? exitCode.$0 ?? 1;
    process.exit(Number(exitCode) || 1);
}
' "${generated_dir}" "${main_sources[0]}" "$@"; then
        log_success 'JavaScript program completed.'
        return 0
    else
        status=$?
        log_error 'JavaScript program failed (exit code %d).' "${status}"
        return "${status}"
    fi
}

run_python() {
    local generated_dir="${project_dir}/build/generated/python/main"
    local entry_relative
    local entry_module
    local status
    local -a main_sources=()

    require_command python3

    while IFS= read -r -d '' source_file; do
        if grep -Eq '^def main\(args\):' "${source_file}"; then
            main_sources+=("${source_file}")
        fi
    done < <(find "${generated_dir}" -type f -name '*.py' -print0)

    if (( ${#main_sources[@]} != 1 )); then
        log_error 'Expected one generated Python entry point, found %d.' "${#main_sources[@]}"
        return 1
    fi

    entry_relative="${main_sources[0]#"${generated_dir}/"}"
    entry_module="${entry_relative%.py}"
    entry_module="${entry_module//\//.}"

    log_info 'Running Python program...'
    # The single-quoted text is Python and must not be expanded by Bash.
    # shellcheck disable=SC2016
    if PYTHONPATH="${generated_dir}${PYTHONPATH:+:${PYTHONPATH}}" python3 -c '
import importlib
import sys
from capy.test.CapyTestRuntime import _unsafe_run

application = importlib.import_module(sys.argv[1])
program = _unsafe_run(application.main(sys.argv[2:]))
program_type = str(program.get("__type", "")) if isinstance(program, dict) else ""
if program_type.endswith("Failed"):
    exit_code = program.get("exit_code", program.get("exitCode", 1))
    if isinstance(exit_code, dict):
        exit_code = exit_code.get("value", exit_code.get("$0", 1))
    sys.exit(int(exit_code) if exit_code else 1)
' "${entry_module}" "$@"; then
        log_success 'Python program completed.'
        return 0
    else
        status=$?
        log_error 'Python program failed (exit code %d).' "${status}"
        return "${status}"
    fi
}

if (( $# == 0 )); then
    log_error 'Missing run target.'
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
        log_error 'Unknown run target: %s' "${target}"
        usage >&2
        exit 2
        ;;
esac

"${script_dir}/build.sh" "${target}" --skip-tests

if [[ "${target}" == 'all' ]]; then
    run_status=0
    for backend in java js python; do
        if "run_${backend}" "$@"; then
            :
        else
            run_status=$?
        fi
    done
    exit "${run_status}"
else
    "run_${target}" "$@"
fi
