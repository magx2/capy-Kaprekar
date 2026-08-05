#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
project_dir="$(cd -- "${script_dir}/.." && pwd)"

# shellcheck source=bin/_log.sh
source "${script_dir}/_log.sh"
# shellcheck source=bin/_capybara-common.sh
source "${script_dir}/_capybara-common.sh"

usage() {
    printf 'Usage: %s [--force]\n' "$(basename -- "$0")"
}

force=false
case "${1:-}" in
    '') ;;
    --force) force=true ;;
    -h | --help)
        usage
        exit 0
        ;;
    *)
        log_error 'Unknown option: %s' "$1"
        usage >&2
        exit 2
        ;;
esac

if (( $# > 1 )); then
    log_error 'Too many arguments.'
    usage >&2
    exit 2
fi

if [[ "${force}" == false ]] && capy_jar_matches_version; then
    log_success 'Capybara %s is already downloaded: %s' "${capy_version}" "${capy_jar}"
    exit 0
fi

if ! command -v curl >/dev/null 2>&1; then
    log_error 'curl is required to download Capybara.'
    exit 1
fi

if ! command -v java >/dev/null 2>&1; then
    log_error 'Java is required to validate and run Capybara.'
    exit 1
fi

download_url="https://github.com/magx2/Capybara/releases/download/release/${capy_version}/capy-${capy_version}.jar"
jar_dir="$(dirname -- "${capy_jar}")"
mkdir -p -- "${jar_dir}"
temporary_jar="$(mktemp "${jar_dir}/.capy-${capy_version}.XXXXXX")"
trap 'rm -f -- "${temporary_jar}"' EXIT

log_info 'Downloading Capybara %s...' "${capy_version}"

if ! curl --fail --location --retry 3 --retry-all-errors \
    --output "${temporary_jar}" \
    "${download_url}"; then
    log_error 'Download failed: %s' "${download_url}"
    exit 1
fi

version_output="$(java -jar "${temporary_jar}" --version)" || version_output=''
if [[ "${version_output}" != "Capybara compiler version: ${capy_version}" &&
    "${version_output}" != "Capybara compiler version: ${capy_version}-SNAPSHOT" ]]; then
    log_error 'Downloaded JAR does not contain Capybara %s.' "${capy_version}"
    if [[ -n "${version_output}" ]]; then
        printf '   JAR reported: %s\n' "${version_output}" >&2
    fi
    exit 1
fi

mv -- "${temporary_jar}" "${capy_jar}"
trap - EXIT

log_success 'Download complete: %s' "${capy_jar}"
