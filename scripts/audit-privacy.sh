#!/bin/bash

set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "${script_dir}/.." && pwd)"
app_path="${1:-}"
failures=0
audit_temp_dir="$(/usr/bin/mktemp -d "${TMPDIR:-/tmp}/minuteglass-audit.XXXXXX")"
trap '/bin/rm -rf "${audit_temp_dir}"' EXIT

say() {
    printf '%s\n' "$*"
}

fail() {
    printf 'privacy audit: ERROR: %s\n' "$*" >&2
    failures=$((failures + 1))
}

plist_value() {
    local plist_path="$1"
    local key_path="$2"
    /usr/libexec/PlistBuddy -c "Print :${key_path}" "${plist_path}" 2>/dev/null || true
}

lint_plist() {
    local plist_path="$1"
    if [[ ! -f "${plist_path}" ]]; then
        fail "missing property list: ${plist_path#"${repo_root}/"}"
        return
    fi
    if ! /usr/bin/plutil -lint "${plist_path}" >/dev/null; then
        fail "invalid property list: ${plist_path#"${repo_root}/"}"
    fi
}

audit_entitlements_file() {
    local entitlements_path="$1"
    local relative_path="${entitlements_path#"${repo_root}/"}"
    lint_plist "${entitlements_path}"
    local entitlements_json
    entitlements_json="$(/usr/bin/plutil -convert json -o - "${entitlements_path}" 2>/dev/null || true)"

    if [[ "${entitlements_json}" != *'"com.apple.security.app-sandbox":true'* ]]; then
        fail "${relative_path} must enable App Sandbox"
    fi

    if /usr/bin/grep -Fq '<key>com.apple.security.network.client</key>' "${entitlements_path}"; then
        fail "${relative_path} contains outgoing network entitlement"
    fi
    if /usr/bin/grep -Fq '<key>com.apple.security.network.server</key>' "${entitlements_path}"; then
        fail "${relative_path} contains incoming network entitlement"
    fi

    local forbidden_key
    for forbidden_key in \
        'com.apple.security.device.audio-input' \
        'com.apple.security.device.camera' \
        'com.apple.security.device.microphone' \
        'com.apple.security.device.bluetooth' \
        'com.apple.security.device.usb' \
        'com.apple.security.personal-information.addressbook' \
        'com.apple.security.personal-information.calendars' \
        'com.apple.security.personal-information.location' \
        'com.apple.security.personal-information.photos-library' \
        'com.apple.security.automation.apple-events' \
        'com.apple.developer.icloud-container-identifiers'; do
        if /usr/bin/grep -Fq "<key>${forbidden_key}</key>" "${entitlements_path}"; then
            fail "${relative_path} contains out-of-scope entitlement ${forbidden_key}"
        fi
    done

    if [[ "${entitlements_json}" != *'"group.com.bigsby.MinuteGlass"'* ]]; then
        fail "${relative_path} does not declare the MinuteGlass App Group"
    fi
}

audit_signed_bundle() {
    local bundle_path="$1"
    local temp_dir
    temp_dir="$(/usr/bin/mktemp -d "${TMPDIR:-/tmp}/minuteglass-privacy.XXXXXX")"

    local bundle_name
    bundle_name="$(/usr/bin/basename "${bundle_path}")"
    local extracted="${temp_dir}/${bundle_name}.entitlements.plist"

    if ! /usr/bin/codesign --verify --strict --verbose=2 "${bundle_path}" >/dev/null 2>&1; then
        fail "signature verification failed for ${bundle_path}"
    fi

    if ! /usr/bin/codesign --display --entitlements :- "${bundle_path}" >"${extracted}" 2>/dev/null; then
        fail "could not extract signed entitlements from ${bundle_path}"
        /bin/rm -rf "${temp_dir}"
        return
    fi

    audit_entitlements_file "${extracted}"
    /bin/rm -rf "${temp_dir}"
}

cd "${repo_root}"
say "Auditing MinuteGlass privacy boundary"

lint_plist "${repo_root}/Config/App-Info.plist"
lint_plist "${repo_root}/Resources/PrivacyInfo.xcprivacy"

while IFS= read -r entitlements_path; do
    audit_entitlements_file "${entitlements_path}"
done < <(/usr/bin/find "${repo_root}/Config" -maxdepth 1 -type f -name '*.entitlements' -print | /usr/bin/sort)

privacy_manifest="${repo_root}/Resources/PrivacyInfo.xcprivacy"
if [[ -f "${privacy_manifest}" ]]; then
    if [[ "$(plist_value "${privacy_manifest}" "NSPrivacyTracking")" != "false" ]]; then
        fail "privacy manifest must set NSPrivacyTracking to false"
    fi
    manifest_json="$(/usr/bin/plutil -convert json -o - "${privacy_manifest}" 2>/dev/null || true)"
    if [[ "${manifest_json}" != *'"NSPrivacyTrackingDomains":[]'* ]]; then
        fail "privacy manifest must contain an empty tracking-domain array"
    fi
    if [[ "${manifest_json}" != *'"NSPrivacyCollectedDataTypes":[]'* ]]; then
        fail "privacy manifest must declare no collected data types"
    fi
    if [[ "${manifest_json}" != *'"NSPrivacyAccessedAPICategoryUserDefaults"'* ]] || [[ "${manifest_json}" != *'"1C8F.1"'* ]]; then
        fail "privacy manifest must declare App Group UserDefaults reason 1C8F.1"
    fi
fi

source_roots=()
[[ -d "${repo_root}/Sources" ]] && source_roots+=("${repo_root}/Sources")
[[ -d "${repo_root}/Packages" ]] && source_roots+=("${repo_root}/Packages")

if (( ${#source_roots[@]} > 0 )); then
    network_pattern='URLSession|URLRequest|NWConnection|NWListener|Network[.]framework|CFNetwork|WKWebView|WebKit|SFSafariViewController|ASWebAuthenticationSession|NSURLConnection|GCDAsyncSocket|Alamofire|Starscream'
    telemetry_pattern='Sentry|Firebase|Crashlytics|TelemetryDeck|Mixpanel|Amplitude|AppCenter|Datadog|NewRelic|PostHog|Segment|GoogleAnalytics|FacebookSDK|Adjust|AppsFlyer|Sparkle|SUUpdater'
    private_api_pattern='/System/Library/PrivateFrameworks|SkyLight[.]framework|CGS[A-Z_]|class-dump|dlopen[[:space:]]*[(].*PrivateFrameworks'

    if /usr/bin/grep -RInE --include='*.swift' --include='*.m' --include='*.mm' --include='*.c' --include='*.h' "${network_pattern}" "${source_roots[@]}" >"${audit_temp_dir}/network.txt" 2>/dev/null; then
        fail "network-capable API or library reference found in shipped source"
        /bin/cat "${audit_temp_dir}/network.txt" >&2
    fi

    if /usr/bin/grep -RInE --include='*.swift' --include='*.m' --include='*.mm' --include='*.c' --include='*.h' "${telemetry_pattern}" "${source_roots[@]}" >"${audit_temp_dir}/telemetry.txt" 2>/dev/null; then
        fail "telemetry, crash-upload, or updater reference found in shipped source"
        /bin/cat "${audit_temp_dir}/telemetry.txt" >&2
    fi

    if /usr/bin/grep -RInE --include='*.swift' --include='*.m' --include='*.mm' --include='*.c' --include='*.h' "${private_api_pattern}" "${source_roots[@]}" >"${audit_temp_dir}/private-api.txt" 2>/dev/null; then
        fail "private-API indicator found in shipped source"
        /bin/cat "${audit_temp_dir}/private-api.txt" >&2
    fi
fi

if /usr/bin/grep -RInE --include='Package.swift' 'package[[:space:]]*[(][[:space:]]*url[[:space:]]*:' "${repo_root}/Packages" >"${audit_temp_dir}/packages.txt" 2>/dev/null; then
    fail "third-party remote Swift package dependency found"
    /bin/cat "${audit_temp_dir}/packages.txt" >&2
fi

if [[ -n "${app_path}" ]]; then
    if [[ "${app_path}" != /* ]]; then
        app_path="${repo_root}/${app_path}"
    fi
    if [[ ! -d "${app_path}" ]] || [[ "${app_path}" != *.app ]]; then
        fail "built-app argument is not an .app bundle: ${app_path}"
    else
        executable="${app_path}/Contents/MacOS/MinuteGlass"
        if [[ ! -x "${executable}" ]]; then
            fail "app executable is missing: ${executable}"
        else
            architectures="$(/usr/bin/lipo -archs "${executable}" 2>/dev/null || true)"
            if [[ " ${architectures} " != *' arm64 '* ]]; then
                fail "packaged app does not contain arm64 architecture"
            fi
        fi

        if ! /usr/bin/find "${app_path}" -name PrivacyInfo.xcprivacy -type f -print -quit | /usr/bin/grep -q .; then
            fail "packaged app does not contain PrivacyInfo.xcprivacy"
        fi

        while IFS= read -r extension_path; do
            audit_signed_bundle "${extension_path}"
        done < <(/usr/bin/find "${app_path}/Contents/PlugIns" -maxdepth 1 -type d -name '*.appex' -print 2>/dev/null | /usr/bin/sort)
        audit_signed_bundle "${app_path}"

        if ! /usr/bin/codesign --verify --deep --strict --verbose=2 "${app_path}" >/dev/null 2>&1; then
            fail "nested signature verification failed for ${app_path}"
        fi
    fi
fi

if (( failures > 0 )); then
    printf 'privacy audit: FAILED with %d issue(s)\n' "${failures}" >&2
    exit 1
fi

say "privacy audit: passed"
say "Note: static checks do not replace runtime network observation or public-release provenance verification."
