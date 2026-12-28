#!/bin/bash

set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "${script_dir}/.." && pwd)"
release_kind="local"
skip_dmg="${MINUTEGLASS_SKIP_DMG:-0}"

usage() {
    printf '%s\n' \
        'Usage: ./scripts/build-app.sh [--local] [--no-dmg]' \
        '' \
        'Builds an arm64 private-local package, signs nested code and the app ad hoc,' \
        'and produces a ZIP (and optional DMG) and SHA256SUMS in dist/.' \
        '' \
        'This script does not create a Developer ID signed or notarized public release.' \
        'It intentionally refuses --public-release so an ad-hoc artifact cannot be mislabeled.'
}

while (( $# > 0 )); do
    case "$1" in
        --local)
            release_kind="local"
            ;;
        --no-dmg)
            skip_dmg=1
            ;;
        --public-release|--notarized)
            printf '%s\n' \
                'build-app: refusing to label an ad-hoc build as a public release.' \
                'Use the reviewed Developer ID and notarization procedure documented in README.md.' >&2
            exit 64
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            printf 'build-app: unknown argument: %s\n' "$1" >&2
            usage >&2
            exit 64
            ;;
    esac
    shift
done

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

sign_inner_code() {
    local container="$1"
    local frameworks_dir="${container}/Contents/Frameworks"
    if [[ ! -d "${frameworks_dir}" ]]; then
        return
    fi

    while IFS= read -r nested_path; do
        /usr/bin/codesign --force --sign - --timestamp=none --options runtime "${nested_path}"
    done < <(/usr/bin/find "${frameworks_dir}" -depth \( -type d -name '*.framework' -o -type f -name '*.dylib' \) -print | /usr/bin/sort)
}

developer_dir="$(choose_developer_dir)"
if [[ ! -d "${developer_dir}" ]]; then
    printf 'build-app: selected developer directory does not exist: %s\n' "${developer_dir}" >&2
    exit 1
fi
export DEVELOPER_DIR="${developer_dir}"
packaging_temp_dir="$(/usr/bin/mktemp -d "${TMPDIR:-/tmp}/minuteglass-packaging.XXXXXX")"
dmg_mount="${packaging_temp_dir}/dmg-mount"
dmg_mounted=0

restore_packaging_state() {
    if (( dmg_mounted == 1 )); then
        /usr/bin/hdiutil detach -quiet "${dmg_mount}" 2>/dev/null || true
    fi
    if [[ -f "${packaging_temp_dir}/MinuteGlass.entitlements" ]]; then
        /usr/bin/ditto "${packaging_temp_dir}/MinuteGlass.entitlements" "${repo_root}/Config/MinuteGlass.entitlements"
    fi
    if [[ -f "${packaging_temp_dir}/MinuteGlassWidgets.entitlements" ]]; then
        /usr/bin/ditto "${packaging_temp_dir}/MinuteGlassWidgets.entitlements" "${repo_root}/Config/MinuteGlassWidgets.entitlements"
    fi
    /bin/rm -rf "${packaging_temp_dir}"
}
trap restore_packaging_state EXIT

cd "${repo_root}"

if [[ "${release_kind}" != "local" ]]; then
    printf 'build-app: unsupported release kind: %s\n' "${release_kind}" >&2
    exit 64
fi

printf 'Using developer directory: %s\n' "${DEVELOPER_DIR}"
/usr/bin/xcodebuild -version

if command -v xcodegen >/dev/null 2>&1; then
    "${repo_root}/scripts/audit-privacy.sh"
    /usr/bin/ditto "${repo_root}/Config/MinuteGlass.entitlements" "${packaging_temp_dir}/MinuteGlass.entitlements"
    /usr/bin/ditto "${repo_root}/Config/MinuteGlassWidgets.entitlements" "${packaging_temp_dir}/MinuteGlassWidgets.entitlements"
    xcodegen generate --spec "${repo_root}/project.yml" --project .
    /usr/bin/ditto "${packaging_temp_dir}/MinuteGlass.entitlements" "${repo_root}/Config/MinuteGlass.entitlements"
    /usr/bin/ditto "${packaging_temp_dir}/MinuteGlassWidgets.entitlements" "${repo_root}/Config/MinuteGlassWidgets.entitlements"
    "${repo_root}/scripts/audit-privacy.sh"
elif [[ -d "${repo_root}/MinuteGlass.xcodeproj" ]]; then
    printf 'xcodegen not found; using existing MinuteGlass.xcodeproj\n'
    "${repo_root}/scripts/audit-privacy.sh"
else
    printf 'build-app: xcodegen is required or an existing MinuteGlass.xcodeproj must be present\n' >&2
    exit 1
fi

work_root="${packaging_temp_dir}/derived"
derived_data="${work_root}/DerivedData"
stage_root="${packaging_temp_dir}/dmg-root"
signing_app="${packaging_temp_dir}/MinuteGlass.app"
dist_dir="${MINUTEGLASS_OUTPUT_DIR:-${repo_root}/dist}"

/bin/mkdir -p "${derived_data}" "${stage_root}" "${dist_dir}"

printf 'Building Release for arm64 with Xcode signing disabled\n'
/usr/bin/xcodebuild \
    -project "${repo_root}/MinuteGlass.xcodeproj" \
    -scheme MinuteGlass \
    -configuration Release \
    -destination 'generic/platform=macOS' \
    -derivedDataPath "${derived_data}" \
    ARCHS=arm64 \
    ONLY_ACTIVE_ARCH=NO \
    CODE_SIGNING_ALLOWED=NO \
    CODE_SIGNING_REQUIRED=NO \
    CODE_SIGN_IDENTITY='' \
    build

built_app="${derived_data}/Build/Products/Release/MinuteGlass.app"
if [[ ! -d "${built_app}" ]]; then
    printf 'build-app: expected app was not produced: %s\n' "${built_app}" >&2
    exit 1
fi
for required_asset in \
    "${built_app}/Contents/Resources/Assets.car" \
    "${built_app}/Contents/Resources/AppIcon.icns" \
    "${built_app}/Contents/Resources/PrivacyInfo.xcprivacy"; do
    if [[ ! -f "${required_asset}" ]]; then
        printf 'build-app: missing required Release asset: %s\n' "${required_asset}" >&2
        exit 1
    fi
done

version="$(/usr/bin/awk -F'"' '/MARKETING_VERSION:/ { print $2; exit }' "${repo_root}/project.yml")"
if [[ -z "${version}" ]]; then
    version="0.0.0"
fi

packaged_app="${dist_dir}/MinuteGlass.app"
zip_name="MinuteGlass-${version}-local-arm64.zip"
dmg_name="MinuteGlass-${version}-local-arm64.dmg"
zip_path="${dist_dir}/${zip_name}"
dmg_path="${dist_dir}/${dmg_name}"
checksum_path="${dist_dir}/SHA256SUMS"

for exact_output in "${packaged_app}" "${zip_path}" "${dmg_path}" "${checksum_path}"; do
    case "${exact_output}" in
        "${dist_dir}/"*) ;;
        *)
            printf 'build-app: refusing unsafe output path: %s\n' "${exact_output}" >&2
            exit 1
            ;;
    esac
done

/bin/rm -rf "${packaged_app}"
/bin/rm -f "${zip_path}" "${dmg_path}" "${checksum_path}"
/usr/bin/ditto "${built_app}" "${signing_app}"
/bin/mkdir -p \
    "${signing_app}/Contents/Resources" \
    "${signing_app}/Contents/PlugIns/MinuteGlassWidgets.appex/Contents/Resources"
/usr/bin/ditto \
    "${repo_root}/Resources/PrivacyInfo.xcprivacy" \
    "${signing_app}/Contents/Resources/PrivacyInfo.xcprivacy"
/usr/bin/ditto \
    "${repo_root}/Resources/Widgets/PrivacyInfo.xcprivacy" \
    "${signing_app}/Contents/PlugIns/MinuteGlassWidgets.appex/Contents/Resources/PrivacyInfo.xcprivacy"
/usr/bin/xattr -cr "${signing_app}"

widget_path="${signing_app}/Contents/PlugIns/MinuteGlassWidgets.appex"
widget_entitlements="${repo_root}/Config/MinuteGlassWidgets.entitlements"
app_entitlements="${repo_root}/Config/MinuteGlass.entitlements"

if [[ ! -d "${widget_path}" ]]; then
    printf 'build-app: embedded widget is missing: %s\n' "${widget_path}" >&2
    exit 1
fi
if [[ ! -f "${widget_entitlements}" ]]; then
    printf 'build-app: widget entitlements are missing: %s\n' "${widget_entitlements}" >&2
    exit 1
fi

printf 'Ad-hoc signing nested widget, then app (private local package only)\n'
sign_inner_code "${widget_path}"
/usr/bin/codesign \
    --force \
    --sign - \
    --timestamp=none \
    --options runtime \
    --entitlements "${widget_entitlements}" \
    "${widget_path}"

sign_inner_code "${signing_app}"
/usr/bin/codesign \
    --force \
    --sign - \
    --timestamp=none \
    --options runtime \
    --entitlements "${app_entitlements}" \
    "${signing_app}"

/usr/bin/codesign --verify --strict --verbose=2 "${widget_path}"
/usr/bin/codesign --verify --deep --strict --verbose=2 "${signing_app}"
"${repo_root}/scripts/audit-privacy.sh" "${signing_app}"

printf 'Creating ZIP\n'
/usr/bin/ditto -c -k --sequesterRsrc --keepParent "${signing_app}" "${zip_path}"
zip_verify_dir="${packaging_temp_dir}/zip-verify"
/bin/mkdir -p "${zip_verify_dir}"
/usr/bin/ditto -x -k --norsrc "${zip_path}" "${zip_verify_dir}"
/usr/bin/codesign --verify --deep --strict --verbose=2 "${zip_verify_dir}/MinuteGlass.app"
"${repo_root}/scripts/audit-privacy.sh" "${zip_verify_dir}/MinuteGlass.app"

if (( skip_dmg == 0 )); then
    printf 'Creating DMG\n'
    /usr/bin/ditto "${signing_app}" "${stage_root}/MinuteGlass.app"
    /bin/ln -s /Applications "${stage_root}/Applications"
    /usr/bin/hdiutil create \
        -quiet \
        -fs HFS+ \
        -format UDZO \
        -volname "MinuteGlass Local" \
        -srcfolder "${stage_root}" \
        "${dmg_path}"
    /usr/bin/hdiutil verify -quiet "${dmg_path}"
    /bin/mkdir -p "${dmg_mount}"
    /usr/bin/hdiutil attach -quiet -readonly -nobrowse -mountpoint "${dmg_mount}" "${dmg_path}"
    dmg_mounted=1
    /usr/bin/codesign --verify --deep --strict --verbose=2 "${dmg_mount}/MinuteGlass.app"
    "${repo_root}/scripts/audit-privacy.sh" "${dmg_mount}/MinuteGlass.app"
    /usr/bin/hdiutil detach -quiet "${dmg_mount}"
    dmg_mounted=0

    (
        cd "${dist_dir}"
        /usr/bin/shasum -a 256 "${zip_name}" "${dmg_name}" >"${checksum_path}"
    )

    printf '\nPrivate local package complete:\n'
    printf '  ZIP: %s\n' "${zip_path}"
    printf '  DMG: %s\n' "${dmg_path}"
    printf '  Checksums: %s\n' "${checksum_path}"
else
    printf 'Skipping DMG creation (ZIP only)\n'
    (
        cd "${dist_dir}"
        /usr/bin/shasum -a 256 "${zip_name}" >"${checksum_path}"
    )

    printf '\nPrivate local package complete:\n'
    printf '  ZIP: %s\n' "${zip_path}"
    printf '  Checksums: %s\n' "${checksum_path}"
fi
printf '\nThese artifacts are ad-hoc signed and not notarized. They are not public releases.\n'
