# MinuteGlass Privacy Contract

Last reviewed: 2026-08-19

MinuteGlass is designed to be offline by construction. This document describes the intended behavior of the open-source project and the checked-in configuration. It does not make claims for binaries that were modified, repackaged, or built from different source.

## Short version

MinuteGlass does not require an account and does not collect, sell, transmit, or receive personal data. The app target has no network client or network server entitlement. It contains no analytics, advertising, telemetry, remote-configuration, or crash-upload SDK.

The app stores only the state needed for its local features. The user can inspect the source, the privacy manifest, and the signed entitlements of a build.

## Data stored on the Mac

The app and widget share a sandboxed App Group named `group.com.bigsby.MinuteGlass`. Depending on which features the user enables, that local store may contain:

| Local field | Why it exists | Default behavior |
| --- | --- | --- |
| Countdown configuration | Daily cutoff, weekday schedule, visual style, selected lens, reserved minutes, reminder settings, and privacy-oriented display choices | Stored locally so settings survive relaunch |
| Active focus session | Optional title, start date, and end date | Present only while the feature is used |
| Time anchors | Optional title, date, and source for manually entered or imported future anchors | Created only by an explicit user action |
| Focus intention | Optional short text entered by the user | Blank until entered |
| Daily history | Day, focus minutes, and completed-session count | Disabled by default; stored only if local history is enabled |

MinuteGlass does not need passwords, account identifiers, contacts, browsing history, app-usage history, keystrokes, pointer activity, window titles, screen contents, precise location, photos, audio, or camera input.

## Calendar-file import

MinuteGlass can read a calendar file selected through a system file picker. The sandbox grants user-selected, read-only file access for that purpose.

- The app does not scan folders for calendars.
- The app does not connect to iCloud, Google Calendar, Microsoft Exchange, or another calendar service.
- The parser considers dated events in the selected file and converts future events into local anchors.
- Imported anchor titles and dates can become part of the local App Group store.
- Import does not modify the source calendar file.

Calendar titles can be sensitive. Do not import a file unless its contents are appropriate to store locally and show in the app or widget.

## Notifications

Reminders are off by default. If the user enables them, macOS may request notification authorization. Notification text is handed to the operating system for local display; MinuteGlass does not send it to a MinuteGlass server.

The operating system, device management configuration, screen-sharing software, or lock-screen notification settings may expose notification content outside the app’s control.

## Widget boundary

The widget reads the minimum shared state it needs from the same App Group. No cloud service or network connection is used to synchronize the app and widget.

The App Group is accessible to correctly signed members of that group. A private local ad-hoc package may not receive the same App Group behavior as a build signed with a valid Apple development or distribution profile.

## Network boundary

The checked-in app entitlement intentionally omits:

- `com.apple.security.network.client`
- `com.apple.security.network.server`

The project also excludes networking and telemetry dependencies. `scripts/audit-privacy.sh` scans the checked-in source and signed builds for common violations.

The lack of a sandbox network entitlement is a meaningful operating-system restriction, but it is not a substitute for reviewing the complete signed artifact. A repackaged build can have different entitlements or behavior.

Downloading MinuteGlass, operating-system update checks, notarization verification, and package-manager activity are performed by the browser, macOS, or package manager—not by the running MinuteGlass app.

## Permissions and entitlements

| Capability | Included | Purpose |
| --- | --- | --- |
| App Sandbox | Yes | Restricts the app to declared capabilities and its containers |
| App Group | Yes | Shares local configuration with the MinuteGlass widget |
| User-selected files, read-only | Yes | Imports a calendar file chosen by the user |
| Outgoing/incoming networking | No | MinuteGlass is offline |
| Accessibility / Input Monitoring | No | MinuteGlass does not observe or control user input |
| Screen Recording | No | MinuteGlass does not read screen contents |
| Contacts / Location / Photos | No | Not needed |
| Camera / Microphone | No | Not needed |
| USB / Bluetooth | No | Not needed |
| Apple Events automation | No | MinuteGlass does not script other apps |
| iCloud | No | No cloud synchronization |

The core countdown requires no permission prompt. Notifications are optional system authorization rather than a broad sandbox entitlement.

## Privacy manifest

`Resources/PrivacyInfo.xcprivacy` declares:

- tracking disabled;
- no tracking domains;
- no collected data types;
- App Group `UserDefaults` access under Apple’s approved `1C8F.1` reason.

The required-reason declaration explains local API use; it does not indicate that MinuteGlass transmits the settings.

## Retention, erasure, and backups

MinuteGlass should retain no unbounded diagnostic log. Optional history is the only intentionally accumulating product data and remains disabled by default.

Removing an anchor, clearing an intention, ending a session, disabling/clearing history, or resetting app data should remove the corresponding app-owned value. Deleting the app alone may not delete its sandbox or App Group container; macOS owns that lifecycle.

Local-first does not mean “never copied by the operating system.” Time Machine, full-disk backups, migration tools, administrator software, or enterprise management may include the app container. Those systems are controlled by the user or administrator, not MinuteGlass.

## Diagnostics and support

MinuteGlass does not upload diagnostics. Before any future diagnostic export is added, it must:

- be explicitly initiated by the user;
- show a preview before saving;
- omit usernames, home-directory paths, serial numbers, network addresses, task/anchor titles, calendar contents, and history by default;
- write only to a user-selected location;
- never upload itself.

## Limits of the guarantee

MinuteGlass cannot protect local data from:

- malware or another process already running with the user’s privileges;
- an administrator or root user;
- screenshots, screen sharing, or cameras pointed at the display;
- system or third-party backups;
- a modified build with different source, signature, or entitlements;
- vulnerabilities in macOS itself.

Open source improves auditability, but a source repository alone does not prove that a downloaded binary matches it. For a public release, use signed source tags, documented build provenance, Developer ID signing, Apple notarization, checksums, deterministic entitlement inspection, and runtime network observation together.

## Verifying a build

From the repository:

```sh
./scripts/audit-privacy.sh
./scripts/validate.sh
```

For a packaged app:

```sh
./scripts/audit-privacy.sh /path/to/MinuteGlass.app
/usr/bin/codesign --display --entitlements :- /path/to/MinuteGlass.app
```

A local ad-hoc signature is not a public trust claim. See the release distinction in [README.md](README.md).

## Changes to this contract

A change that adds networking, a permission, a collected-data category, cloud sync, telemetry, a new runtime dependency, or broader file access must update this document, the privacy manifest when applicable, the threat model in [SECURITY.md](SECURITY.md), and the automated privacy audit in the same reviewed change.
