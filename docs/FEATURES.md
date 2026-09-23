# MinuteGlass Feature Contract

This document prioritizes product behavior without turning roadmap language into a release claim. The implementation and passing tests remain the source of truth.

## Product principle

MinuteGlass is a day-awareness tool, not an activity-monitoring product. It should answer “How much of this chosen span is left?” without observing applications, websites, windows, input, or screen contents.

## P0: release foundation

These behaviors define the first complete private local release.

### Day countdown

- Show whole minutes remaining until the next local midnight by default.
- Round positive partial minutes upward so a final partial minute does not display zero.
- Support a custom daily cutoff and optional per-weekday cutoffs.
- Support three explicit post-cutoff behaviors: hold at zero, show overtime, or roll forward to the next scheduled cutoff.
- Recompute from absolute dates after launch, foregrounding, sleep/wake, timezone change, and significant clock change.
- Use the current calendar and timezone; never assume every civil day is exactly 86,400 seconds.

### Menu-bar presentation

- Number-only behavior provides clean-room parity with the public 1440 concept.
- Optional suffix, hours/minutes, percentage, and icon-only modes.
- A status item remains understandable to VoiceOver even in icon-only mode.
- Menu-bar width is bounded for notched and crowded displays.
- Urgency color can be disabled and is never the only state cue.

### Time lenses

- **Day:** current daily cutoff.
- **Focus:** explicitly started local focus session; falls back safely to Day when no session is active.
- **Next:** nearest future anchor; falls back safely to Day when no anchor exists.

### Honest time budget

- A user can reserve minutes for breaks, transitions, travel, or personal time.
- The app reports usable minutes as a derived local value, never as a productivity score.
- Reserved time never creates a negative usable budget.

### Local anchors

- Users can create future anchors manually.
- Users can select a local `.ics` file for read-only import.
- Import reads the selected file only and never connects to a calendar service.
- Imported future event title/date pairs become local anchors only after the user’s import action.
- Malformed files fail safely and do not modify the source file.

### Focus and history

- Focus sessions are explicitly initiated and have a title, start, and end.
- No app, browser, window, keyboard, pointer, or idle monitoring.
- Local history is off by default.
- When enabled, history stores only day-level focus minutes and completed-session count.

### Widget

- The widget reads the same local App Group state as the app.
- It displays a date-derived snapshot and does not run a persistent helper.
- Missing, corrupt, or unavailable shared state falls back to safe defaults.

### Privacy and distribution

- App Sandbox enabled.
- No incoming or outgoing network entitlement.
- User-selected read-only file access only.
- No third-party runtime dependency.
- Privacy manifest declares no tracking or collected data and accurately declares App Group `UserDefaults` usage.
- Private local packages are labeled `local-arm64`, ad-hoc signed nested-code-first, and never described as notarized.

## P1: high-value quality of life

P1 features are appropriate only after P0 is reliable.

- Named profiles for weekday, class, deep-work, weekend, night-shift, and presentation contexts.
- Pause, resume, extend, finish, and abandon focus sessions.
- Optional local notification thresholds requested only after the user enables reminders.
- Generic notification text by default so labels do not leak on a lock screen.
- App Intents for getting remaining time, changing a profile/lens, and controlling a focus session.
- Keyboard navigation throughout; global shortcuts only through a public mechanism that requires neither Accessibility nor Input Monitoring.
- Small and medium WidgetKit layouts driven by the same core calculations.
- Presentation Privacy mode that redacts task and anchor titles from menu bar, widget, HUD, and notifications.
- Full reset/export flows with local preview and no automatic upload.

## P2: bounded innovations

These features add value only if they preserve the no-surveillance model.

### Now / next / later

A compact view can combine the current lens, the next transition, and a few user-supplied anchors. It must not become an unbounded task manager or passive activity database.

### Manual time allocation

Users may divide available time into a few manual buckets such as focus, class, admin, break, or personal time. The useful result is unallocated time, not a behavioral grade or streak.

### Presentation HUD

- Large countdown or count-up display using public AppKit/SwiftUI behavior.
- Labels redacted by default in Presentation Privacy mode.
- Optional placement on a user-selected screen.
- If that display disconnects, move the HUD fully onto the main screen.
- Never change display resolution, refresh rate, brightness, color profile, arrangement, or power state.

### Battery-aware behavior

- Menu-bar text changes only at the precision it displays.
- Seconds animate only while a second-precision surface is visible.
- Decorative animation stops when hidden and respects Low Power Mode and Reduce Motion.
- Wake triggers recomputation rather than catch-up ticking.

### Optional calendar account integration

Direct EventKit access is intentionally not part of P0. If later considered, it requires just-in-time authorization, selected calendars, a narrow time window, ephemeral event details, title redaction by default, no attendee/note persistence, and a full privacy/threat-model review.

## Non-goals

- App, website, window, browser, keyboard, pointer, or idle tracking.
- Blocking or terminating other apps.
- Screen Recording, Accessibility, Input Monitoring, or arbitrary Apple Events.
- Accounts, social features, leaderboards, guilt mechanics, or mandatory streaks.
- Cloud sync, analytics, ads, telemetry, remote configuration, crash upload, or an in-app network updater.
- AI-generated planning or any cloud AI dependency.
- Automatic file-system or calendar-account scanning.
- Display-resolution or monitor-control functionality.
- Private or undocumented APIs.

## P0 acceptance matrix

| Area | Acceptance criterion |
| --- | --- |
| Correctness | Known-date tests pass for rounding, midnight, custom cutoff, overtime, roll-forward, weekday schedule, leap date, DST in both directions, and non-hour-offset timezones |
| Lifecycle | First visible value is correct after launch, relaunch, sleep/wake, timezone change, and manual clock change |
| Fallbacks | Missing focus session/anchor, corrupt defaults, and unavailable App Group never leave the status item blank or crash the app |
| Privacy | Clean core launch requests no protected-resource permission; reminders/files are initiated explicitly |
| Sandbox | Signed app and widget contain App Sandbox and the intended App Group; app has user-selected read-only file access only |
| Offline | Source/config audit finds no networking or telemetry path; signed entitlements have no network client/server capability; runtime observation is recorded separately |
| Energy | No one-second background polling for a minute-level display; CPU settles at idle with UI closed |
| Accessibility | VoiceOver exposes label/value, keyboard paths work, 200% text does not clip, color is not the only cue, and Reduce Motion is respected |
| Packaging | App is `arm64`, nested widget is signed before the app, signature verifies, ZIP/DMG/checksums are produced, and local artifacts are labeled as non-notarized |
| Open source | Source tag, MIT license, clean-room record, build instructions, privacy contract, and security policy are present |

## Validation language

Reports must distinguish:

- pure unit tests;
- Xcode build/test results;
- static privacy and entitlement audits;
- ad-hoc package/signature verification;
- runtime network observation;
- physical-Mac notification/widget testing;
- interactive accessibility and visual QA;
- Developer ID and notarization verification.

Passing one category does not imply the others.
