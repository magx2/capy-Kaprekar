#!/usr/bin/env bash

if [[ -z "${NO_COLOR:-}" && ( -t 2 || -n "${FORCE_COLOR:-}" ) ]]; then
    _log_blue=$'\033[34m'
    _log_green=$'\033[32m'
    _log_yellow=$'\033[33m'
    _log_red=$'\033[31m'
    _log_reset=$'\033[0m'
else
    _log_blue=''
    _log_green=''
    _log_yellow=''
    _log_red=''
    _log_reset=''
fi

_log_message() {
    local color=$1
    local emoji=$2
    local format=$3
    shift 3

    printf '%s%s  ' "${color}" "${emoji}" >&2
    # The logging API intentionally accepts printf-style format strings.
    # shellcheck disable=SC2059
    printf "${format}" "$@" >&2
    printf '%s\n' "${_log_reset}" >&2
}

log_info() {
    _log_message "${_log_blue}" 'ℹ️' "$@"
}

log_success() {
    _log_message "${_log_green}" '✅' "$@"
}

log_warning() {
    _log_message "${_log_yellow}" '⚠️' "$@"
}

log_error() {
    _log_message "${_log_red}" '❌' "$@"
}
