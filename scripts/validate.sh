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
    elif [[ -d "/Applications/Xcode.app/Contents/Developer" ]]; then
        printf '%s\n' "/Applications/Xcode.app/Contents/Developer"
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

restore_validation_state() {
    if [[ -f "${validation_temp_dir}/MinuteGlass.entitlements" ]]; then
        /usr/bin/ditto "${validation_temp_dir}/MinuteGlass.entitlements" "${repo_root}/Config/MinuteGlass.entitlements"
    fi
    if [[ -f "${validation_temp_dir}/MinuteGlassWidgets.entitlements" ]]; then
        /usr/bin/ditto "${validation_temp_dir}/MinuteGlassWidgets.entitlements" "${repo_root}/Config/MinuteGlassWidgets.entitlements"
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
core_scratch_path="${validation_temp_dir}/core-scratch"
/usr/bin/xcrun swift test \
    --package-path "${repo_root}/Packages/MinuteGlassCore" \
    --scratch-path "${core_scratch_path}" \
    --disable-sandbox \
    -Xbuild-tools-swiftc -module-cache-path -Xbuild-tools-swiftc "${validation_temp_dir}/module-cache" \
    -Xswiftc -module-cache-path -Xswiftc "${validation_temp_dir}/module-cache"

if command -v xcodegen >/dev/null 2>&1; then
    printf 'Generating MinuteGlass.xcodeproj from project.yml\n'
    /usr/bin/ditto "${repo_root}/Config/MinuteGlass.entitlements" "${validation_temp_dir}/MinuteGlass.entitlements"
    /usr/bin/ditto "${repo_root}/Config/MinuteGlassWidgets.entitlements" "${validation_temp_dir}/MinuteGlassWidgets.entitlements"
    xcodegen generate --spec "${repo_root}/project.yml" --project .
    /usr/bin/ditto "${validation_temp_dir}/MinuteGlass.entitlements" "${repo_root}/Config/MinuteGlass.entitlements"
    /usr/bin/ditto "${validation_temp_dir}/MinuteGlassWidgets.entitlements" "${repo_root}/Config/MinuteGlassWidgets.entitlements"
    "${repo_root}/scripts/audit-privacy.sh"
elif [[ -d "${repo_root}/MinuteGlass.xcodeproj" ]]; then
    printf 'xcodegen not found; using existing MinuteGlass.xcodeproj\n'
    "${repo_root}/scripts/audit-privacy.sh"
else
    printf 'validate: xcodegen is required or an existing MinuteGlass.xcodeproj must be present\n' >&2
    exit 1
fi

derived_data="${validation_temp_dir}/DerivedData"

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
