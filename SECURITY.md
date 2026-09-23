# Security Policy

MinuteGlass is a small offline utility, but its local labels, calendar anchors, and release integrity still deserve a defined security boundary.

## Supported versions

Security fixes are made on the current development branch and the most recent tagged release. Pre-release and private ad-hoc builds are development artifacts and may not receive backports.

## Reporting a vulnerability

Prefer the repository host’s private vulnerability-reporting or Security Advisory feature. Do not post secrets, exploit details, private calendar content, or personally identifying diagnostics in a public issue.

If private reporting is not available, open a minimal public issue asking the maintainers to establish a private contact channel. Include no exploit instructions or sensitive data in that issue.

A useful private report includes:

- the affected source tag or exact artifact checksum;
- macOS and Mac architecture;
- whether the artifact was local ad-hoc, development signed, or notarized;
- the smallest reproduction that does not contain private data;
- expected versus observed behavior;
- the security or privacy impact;
- any proposed mitigation.

Maintainers should acknowledge a complete private report, reproduce it when feasible, avoid publishing exploit details before a fix is available, and credit the reporter if requested.

## Security boundaries

### In scope

- Escape from the declared App Sandbox behavior.
- Unexpected network activity or a network entitlement in a release.
- Unauthorized access to files not explicitly selected by the user.
- Leakage of focus labels, imported anchor titles, or local history.
- Widget/App Group access by an unintended code-signed component.
- Unsafely parsed calendar-file input that causes code execution, memory corruption, path traversal, or unbounded resource use.
- Release substitution, signature problems, dependency compromise, or a mismatch between published source and binary.
- Use of a private API or undeclared privacy-sensitive capability.
- Diagnostic or notification behavior that exposes content contrary to the privacy contract.

### Outside the app’s protection boundary

- An already compromised administrator/root account or operating system.
- A modified or repackaged binary with different source or entitlements.
- Shoulder surfing, cameras, or user-enabled screen sharing.
- Data copied by Time Machine, migration, enterprise management, or another user-controlled backup tool.
- Social engineering unrelated to the published MinuteGlass artifacts.

These limitations do not make a reproducible product flaw unreportable; they clarify what the app can technically guarantee.

## Threat model

| Threat | Primary control |
| --- | --- |
| Accidental or intentional exfiltration | App Sandbox with no network entitlement; no networking or telemetry dependency; source and built-artifact audit |
| Overbroad local access | User-selected read-only file entitlement only; no folder scanning; no broad home-directory access |
| Sensitive labels exposed on screen | Minimal labels, privacy-aware UI, and future presentation-redaction requirements |
| Imported file attacks | Bounded UTF-8 parsing, no script execution, no network fetches, fuzz/edge-case tests as the parser grows |
| Supply-chain compromise | Apple frameworks only at runtime, reviewed XcodeGen project spec, lock down any future build-only dependency, publish checksums and provenance |
| Binary/source mismatch | Signed source tags, clean release environment, notarization, checksums, and entitlement verification |
| Timer integrity errors | Recompute from absolute dates and injected calendars rather than trusting accumulated ticks; DST/timezone/sleep tests |
| Unbounded local retention | History off by default; bounded diagnostics; explicit erasure behavior |

## Secure development rules

- Use public documented Apple APIs only.
- Keep `com.apple.security.app-sandbox` enabled.
- Do not add network client or server entitlements.
- Do not add Accessibility, Input Monitoring, Screen Recording, Apple Events, Contacts, Location, Photos, Camera, Microphone, USB, Bluetooth, or iCloud capabilities without a separately reviewed product and threat-model change.
- Do not add analytics, advertisements, telemetry, remote configuration, crash uploading, web views, automatic update frameworks, or opaque binary dependencies.
- Treat imported calendar text as untrusted input.
- Do not log user-entered titles, intentions, calendar content, paths, or shared defaults values.
- Never store signing certificates, API keys, notarization credentials, or provisioning profiles in the repository.
- Review `PRIVACY.md`, the privacy manifest, entitlements, and `scripts/audit-privacy.sh` in the same change whenever the boundary changes.

## Dependency policy

The shipped app should contain no third-party runtime dependencies. A proposal to add one must explain:

1. the user value that cannot reasonably be achieved with Apple frameworks;
2. its license, maintainer, source and release provenance;
3. its transitive dependencies;
4. its privacy manifest and required-reason APIs;
5. its networking, file, process, and dynamic-code behavior;
6. how it will be pinned, updated, audited, and removed;
7. the final binary-size and attack-surface effect.

Build-only tools such as XcodeGen are not embedded into the app, but their versions and generated changes still require review.

## Release security

`scripts/build-app.sh` creates only a private local package. It signs the nested widget before the app with an ad-hoc identity and labels the ZIP and DMG `local-arm64`.

Ad-hoc signing is not Developer ID signing and is not notarization. It must never be described as a trusted public release.

Public distribution requires a clean tagged build, intended Developer ID identity, nested-code-first signing, hardened runtime, Apple notarization, stapling, Gatekeeper assessment, exact-artifact privacy audit, runtime offline observation, and post-stapling checksums. Credentials must be supplied by the release operator through Apple-supported secure storage, never hard-coded into a script or repository file.

## Security verification

Run:

```sh
./scripts/validate.sh
./scripts/build-app.sh
audit_dir="$(mktemp -d /tmp/minuteglass-release-audit.XXXXXX)"
ditto -x -k dist/MinuteGlass-1.0.0-local-arm64.zip "$audit_dir"
./scripts/audit-privacy.sh "$audit_dir/MinuteGlass.app"
```

These deterministic checks complement—but do not replace—interactive accessibility testing, calendar import testing with adversarial files, physical Apple Silicon testing, runtime network observation, Developer ID validation, and Apple notarization for a public artifact.
