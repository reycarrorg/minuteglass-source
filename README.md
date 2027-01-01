<div align="center">
  <h1>MinuteGlass</h1>
  <p><strong>See how much time remains before midnight, a cutoff or your next commitment.</strong></p>
  <p>macOS 14+ · Menu bar and widget · Public source export</p>
  <p><a href="#first-countdown">First countdown</a> · <a href="#requirements">Requirements</a> · <a href="#build-and-test">Build and test</a> · <a href="#privacy-at-a-glance">Privacy</a> · <a href="#license">License</a></p>
</div>

## First countdown

1. This checkout contains source only. Start with [requirements](#requirements). Validate the checkout and follow [private local packaging](#private-local-package) for a local app.
2. Open the app and compare the menu-bar value with the minutes until local midnight. Try a cutoff one hour from now to see how it changes the countdown.
3. Add a manual anchor to try a specific deadline without importing a calendar. Use a focus session when you want to track a duration instead.
4. Compare the widget and menu bar after a preference change. If they disagree, check the signing profile and shared App Group before diagnosing the time calculation.

### Follow a countdown through the code

| Area | Where to look |
| --- | --- |
| Time calculations and core tests | [MinuteGlassCore](Packages/MinuteGlassCore) |
| Menu-bar state and preferences | [App model](Sources/App/AppModel.swift) |
| Widget updates | [Timeline provider](Sources/Widgets/MinuteGlassWidgetProvider.swift) |
| Target configuration | [XcodeGen project](project.yml) |

This public source export starts from the private development snapshot at
`22927c6`. It contains no private Git history, signing team identifier, or
prebuilt application. Build and runtime evidence for a new candidate must be
checked separately before calling it testable.

MinuteGlass is a native, open-source macOS menu-bar companion that makes the time left in a day visible without watching what you do.

At its simplest, MinuteGlass shows the minutes remaining until midnight. It can also count toward a personal cutoff, a focus session, or a future anchor that you add yourself. The app is designed to work offline, use public Apple APIs, and keep its state on the Mac.

> [!IMPORTANT]
> MinuteGlass is an independent clean-room project. It is not affiliated with, endorsed by, or derived from the source code or assets of 1440. See [the clean-room policy](docs/CLEAN_ROOM.md).

## Privacy at a glance

- No account, analytics, advertising, telemetry, remote configuration, or uploaded crash reports.
- No outgoing or incoming network entitlement.
- No Accessibility, Input Monitoring, Screen Recording, Contacts, Location, Camera, Microphone, Bluetooth, or USB access.
- Core use requires no permission prompt.
- Calendar anchors come only from a calendar file the user explicitly selects; MinuteGlass does not connect to a calendar account.
- Preferences and optional local history stay in the MinuteGlass App Group so the app and its widget can share them.
- The repository has no third-party runtime dependencies.

The full data map, limitations, and verification steps are in [PRIVACY.md](PRIVACY.md).

## Product shape

The current product foundation covers:

- minutes remaining until midnight or a configurable daily cutoff;
- per-weekday cutoffs and explicit after-cutoff behavior;
- number, minutes, hours/minutes, percentage, and icon-only menu-bar styles;
- day, focus-session, and next-anchor time lenses;
- an honest usable-time budget after subtracting reserved time;
- manually created anchors and user-selected `.ics` file import;
- optional reminders and local history;
- a macOS widget that reads the same local state.

[FEATURES.md](docs/FEATURES.md) separates the release contract from later ideas. A feature is not considered shipped merely because it appears in a roadmap or model.

## Requirements

- macOS 14 or later.
- Xcode 27 matching `project.yml`. The scripts prefer `/Applications/Xcode-beta.app/Contents/Developer` when present, then fall back to the selected developer directory. Set `MINUTEGLASS_DEVELOPER_DIR` for a specific installation.
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) available as `xcodegen`.
- An Apple Silicon Mac for the default `arm64` build and test destination.

To use a different Xcode installation without changing the machine-wide selection, set the task-specific `MINUTEGLASS_DEVELOPER_DIR` variable:

```sh
MINUTEGLASS_DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer" ./scripts/validate.sh
```

The override above takes priority over Xcode beta. If neither is available, the scripts check for an existing directory in `DEVELOPER_DIR` before falling back to `xcode-select -p`.

## Build and test

Run the full deterministic validation pass:

```sh
./scripts/validate.sh
```

The validation pass:

1. checks property lists and JSON asset metadata;
2. audits source, entitlements, and the privacy manifest;
3. runs the standalone `MinuteGlassCore` tests;
4. regenerates `MinuteGlass.xcodeproj` from `project.yml`;
5. builds the app and widget for `arm64`, then runs the already-built app smoke-test bundle directly.

The generated Xcode project and derived output are intentionally ignored by Git.

## Private local package

Create a private, local, ad-hoc-signed package:

```sh
./scripts/build-app.sh
```

The script builds Release for `arm64`, signs nested code beginning with `MinuteGlassWidgets.appex`, signs `MinuteGlass.app` last, audits the signed result, and writes these artifacts to `dist/`:

- `MinuteGlass-<version>-local-arm64.zip`
- `MinuteGlass-<version>-local-arm64.dmg`
- `SHA256SUMS`

An ad-hoc signature is suitable only for personal local testing. It has no trusted developer identity, notarization ticket, or public-distribution assurance. Gatekeeper may warn or reject it on another Mac, and App Group/widget behavior can depend on a valid development or distribution profile.

The ZIP and DMG are the authoritative local packages: they are created and audited in a clean temporary directory before being copied into `dist/`. The script deliberately does not leave an unpacked app inside this file-provider-managed Documents folder, because Finder metadata can be attached there and invalidate an otherwise correct ad-hoc signature. Open the DMG and drag `MinuteGlass.app` to Applications, or extract the ZIP into a normal local applications folder.

The packaging script intentionally refuses `--public-release`. A public build must be Developer ID signed, notarized by Apple, stapled, re-audited, and clearly labeled as such. See [Public release requirements](#public-release-requirements).

## Public release requirements

Do not rename a local artifact or present it as a public release. Before publishing any binary, a release operator must:

1. build from a reviewed, signed source tag in a clean environment;
2. run `./scripts/validate.sh`;
3. archive for `arm64` or an intentionally tested Universal target;
4. sign every nested framework and extension with the intended Developer ID Application identity, then sign the app container;
5. preserve the checked-in sandbox/privacy entitlements and confirm no networking entitlement was added;
6. submit the signed artifact to Apple notarization, wait for acceptance, and inspect the notarization log;
7. staple the ticket to the app and DMG where supported;
8. run `spctl`, `codesign`, architecture, privacy, launch, widget, and offline network-observation checks on the exact publishable artifact;
9. generate new checksums after notarization and stapling;
10. publish the matching source tag, license, checksums, and release notes.

This repository does not store signing certificates, Apple credentials, provisioning profiles, or notarization secrets.

## Privacy verification

Audit source and configuration:

```sh
./scripts/audit-privacy.sh
```

Audit an app extracted from the authoritative ZIP, including its signed entitlements and architecture:

```sh
audit_dir="$(mktemp -d /tmp/minuteglass-release-audit.XXXXXX)"
ditto -x -k dist/MinuteGlass-1.0.0-local-arm64.zip "$audit_dir"
./scripts/audit-privacy.sh "$audit_dir/MinuteGlass.app"
```

The audit is a strong deterministic check, not proof against every malicious binary modification. Public trust also depends on release provenance, reproducible build evidence, signing, notarization, and runtime observation.

## Contributing

Read [CONTRIBUTING.md](CONTRIBUTING.md), [SECURITY.md](SECURITY.md), [PRIVACY.md](PRIVACY.md), and [the clean-room policy](docs/CLEAN_ROOM.md) before changing behavior or dependencies.

Privacy is a release invariant. A contribution that introduces networking, activity surveillance, a private API, an undeclared permission, or an opaque runtime dependency is out of scope unless the privacy and product model is explicitly reconsidered first.

## License

MinuteGlass is available under the [MIT License](LICENSE).
