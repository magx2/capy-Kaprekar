# Shared Capybara compiler version and JAR resolution.

properties_file="${project_dir}/capybara.properties"

if [[ ! -f "${properties_file}" ]]; then
    log_error 'Missing Capybara properties file: %s' "${properties_file}"
    exit 1
fi

capy_version=''
while IFS='=' read -r property_name property_value; do
    property_name="${property_name//[[:space:]]/}"
    if [[ "${property_name}" == 'version' ]]; then
        property_value="${property_value%%#*}"
        capy_version="${property_value//[[:space:]]/}"
    fi
done < "${properties_file}"

if [[ ! "${capy_version}" =~ ^[0-9]+([.][0-9]+){2}([-+][0-9A-Za-z.-]+)?$ ]]; then
    log_error 'Invalid or missing Capybara version in %s' "${properties_file}"
    exit 1
fi

capy_jar="${project_dir}/build/tools/capy.jar"

capy_jar_matches_version() {
    local version_output

    [[ -s "${capy_jar}" ]] || return 1
    command -v java >/dev/null 2>&1 || return 1
    version_output="$(java -jar "${capy_jar}" --version 2>/dev/null)" || return 1
    [[ "${version_output}" == "Capybara compiler version: ${capy_version}" ||
        "${version_output}" == "Capybara compiler version: ${capy_version}-SNAPSHOT" ]]
}

ensure_capy_jar() {
    if ! capy_jar_matches_version; then
        log_info 'Capybara %s is missing or does not match the configured version.' "${capy_version}"
        "${script_dir}/download.sh" --force
    fi
}
