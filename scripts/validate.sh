#!/bin/bash

set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "${script_dir}/.." && pwd)"

choose_developer_dir() {
    if [[ -n "${MINUTEGLASS_DEVELOPER_DIR:-}" ]]; then
        printf '%s\n' "${MINUTEGLASS_DEVELOPER_DIR}"
    elif [[ -d "/Applications/Xcode-beta.app/Contents/Developer" ]]; then
        printf '%s\n' "/Applications/Xcode-beta.app/Contents/Developer"
    elif [[ -n "${DEVELOPER_DIR:-}" ]] && [[ -d "${DEVELOPER_DIR}" ]]; then
        printf '%s\n' "${DEVELOPER_DIR}"
    else
        /usr/bin/xcode-select -p
    fi
}

developer_dir="$(choose_developer_dir)"
if [[ ! -d "${developer_dir}" ]]; then
    printf 'validate: selected developer directory does not exist: %s\n' "${developer_dir}" >&2
    exit 1
fi
export DEVELOPER_DIR="${developer_dir}"
validation_temp_dir="$(/usr/bin/mktemp -d "${TMPDIR:-/tmp}/minuteglass-validation.XXXXXX")"
core_lock_path="/tmp/minuteglass-core-validation.lock"
core_lock_acquired=0

restore_validation_state() {
    if [[ -f "${validation_temp_dir}/MinuteGlass.entitlements" ]]; then
        /usr/bin/ditto "${validation_temp_dir}/MinuteGlass.entitlements" "${repo_root}/Config/MinuteGlass.entitlements"
    fi
    if [[ -f "${validation_temp_dir}/MinuteGlassWidgets.entitlements" ]]; then
        /usr/bin/ditto "${validation_temp_dir}/MinuteGlassWidgets.entitlements" "${repo_root}/Config/MinuteGlassWidgets.entitlements"
    fi
    if (( core_lock_acquired == 1 )); then
        /bin/rmdir "${core_lock_path}" 2>/dev/null || true
    fi
    /bin/rm -rf "${validation_temp_dir}"
}
trap restore_validation_state EXIT

cd "${repo_root}"

printf 'Using developer directory: %s\n' "${DEVELOPER_DIR}"
/usr/bin/xcodebuild -version

required_files=(
    "project.yml"
    "Config/App-Info.plist"
    "Config/MinuteGlass.entitlements"
    "Config/Widget-Info.plist"
    "Config/MinuteGlassWidgets.entitlements"
    "Resources/PrivacyInfo.xcprivacy"
    "Resources/App/Assets.xcassets/Contents.json"
    "Resources/App/Assets.xcassets/AccentColor.colorset/Contents.json"
)

for required_file in "${required_files[@]}"; do
    if [[ ! -f "${required_file}" ]]; then
        printf 'validate: missing required file: %s\n' "${required_file}" >&2
        exit 1
    fi
done

while IFS= read -r plist_path; do
    /usr/bin/plutil -lint "${plist_path}"
done < <(/usr/bin/find Config Resources -type f \( -name '*.plist' -o -name '*.entitlements' -o -name '*.xcprivacy' \) -print | /usr/bin/sort)

while IFS= read -r json_path; do
    /usr/bin/jq -e . "${json_path}" >/dev/null
done < <(/usr/bin/find Resources -type f -name '*.json' -print | /usr/bin/sort)

"${repo_root}/scripts/audit-privacy.sh"

printf 'Running MinuteGlassCore tests\n'
core_scratch_path="/tmp/minuteglass-core-validation"
if [[ "${core_scratch_path}" != "/tmp/minuteglass-core-validation" ]]; then
    printf 'validate: refusing unsafe core scratch path: %s\n' "${core_scratch_path}" >&2
    exit 1
fi

# The intentionally fixed scratch path keeps builds away from file-provider
# metadata, but concurrent validations must not recreate it under each other.
for _ in $(/usr/bin/seq 1 60); do
    if /bin/mkdir "${core_lock_path}" 2>/dev/null; then
        core_lock_acquired=1
        break
    fi
    /bin/sleep 0.5
done
if (( core_lock_acquired != 1 )); then
    printf 'validate: timed out waiting for the core scratch lock: %s\n' "${core_lock_path}" >&2
    exit 1
fi
/bin/rm -rf "${core_scratch_path}"
/bin/mkdir -p "${core_scratch_path}"
/usr/bin/xcrun swift test \
    --package-path "${repo_root}/Packages/MinuteGlassCore" \
    --scratch-path "${core_scratch_path}"
/bin/rmdir "${core_lock_path}"
core_lock_acquired=0

if ! command -v xcodegen >/dev/null 2>&1; then
    printf 'validate: xcodegen is required but was not found on PATH\n' >&2
    exit 1
fi

printf 'Generating MinuteGlass.xcodeproj from project.yml\n'
/usr/bin/ditto "${repo_root}/Config/MinuteGlass.entitlements" "${validation_temp_dir}/MinuteGlass.entitlements"
/usr/bin/ditto "${repo_root}/Config/MinuteGlassWidgets.entitlements" "${validation_temp_dir}/MinuteGlassWidgets.entitlements"
xcodegen generate --spec "${repo_root}/project.yml" --project .
/usr/bin/ditto "${validation_temp_dir}/MinuteGlass.entitlements" "${repo_root}/Config/MinuteGlass.entitlements"
/usr/bin/ditto "${validation_temp_dir}/MinuteGlassWidgets.entitlements" "${repo_root}/Config/MinuteGlassWidgets.entitlements"
"${repo_root}/scripts/audit-privacy.sh"

derived_data="${repo_root}/.derived/validation"
case "${derived_data}" in
    "${repo_root}/.derived/"*) ;;
    *)
        printf 'validate: refusing unsafe derived-data path: %s\n' "${derived_data}" >&2
        exit 1
        ;;
esac
/bin/rm -rf "${derived_data}"

printf 'Building MinuteGlass and its test bundle for arm64\n'
/usr/bin/xcodebuild \
    -project "${repo_root}/MinuteGlass.xcodeproj" \
    -scheme MinuteGlass \
    -configuration Debug \
    -destination 'platform=macOS,arch=arm64' \
    -derivedDataPath "${derived_data}" \
    ARCHS=arm64 \
    ONLY_ACTIVE_ARCH=NO \
    CODE_SIGNING_ALLOWED=NO \
    CODE_SIGNING_REQUIRED=NO \
    build-for-testing

# Xcode 27 beta can leave a menu-bar test host waiting indefinitely for a
# launcher worker even after it has built a valid XCTest bundle. Run that
# already-built bundle directly so validation remains deterministic and does
# not depend on the beta test-host launcher.
debug_app="${derived_data}/Build/Products/Debug/MinuteGlass.app"
test_bundle="${debug_app}/Contents/PlugIns/MinuteGlassTests.xctest"
test_macos="${test_bundle}/Contents/MacOS"
app_debug_dylib="${debug_app}/Contents/MacOS/MinuteGlass.debug.dylib"

for test_artifact in "${test_bundle}" "${test_macos}" "${app_debug_dylib}"; do
    if [[ ! -e "${test_artifact}" ]]; then
        printf 'validate: expected test artifact is missing: %s\n' "${test_artifact}" >&2
        exit 1
    fi
done

/usr/bin/ditto "${app_debug_dylib}" "${test_macos}/MinuteGlass.debug.dylib"
printf 'Running MinuteGlass app smoke tests\n'
/usr/bin/env \
    LLVM_PROFILE_FILE="${validation_temp_dir}/MinuteGlass-%p.profraw" \
    /usr/bin/xcrun xctest "${test_bundle}"

printf 'Validation passed. This covers deterministic, build, and static privacy checks; it does not claim notarization, runtime network observation, or interactive visual QA.\n'
