# Contributing to MinuteGlass

Thank you for helping build a calm, private, open-source macOS time companion.

MinuteGlass accepts contributions that preserve three invariants:

1. the app remains useful without an account or internet connection;
2. it does not watch how the user operates the Mac;
3. every behavior is implemented independently under the clean-room policy.

Read [PRIVACY.md](PRIVACY.md), [SECURITY.md](SECURITY.md), [docs/FEATURES.md](docs/FEATURES.md), and [docs/CLEAN_ROOM.md](docs/CLEAN_ROOM.md) before starting.

## Development setup

Requirements:

- macOS 14 or later;
- Apple Silicon for the default build/test destination;
- Xcode 27, or a compatible Xcode explicitly selected with `MINUTEGLASS_DEVELOPER_DIR`;
- the checked-in `MinuteGlass.xcodeproj`; XcodeGen is optional for regeneration from `project.yml`.

Validate the repository before and after a change:

```sh
./scripts/validate.sh
```

Build the private local artifact only when package-level verification is useful:

```sh
./scripts/build-app.sh
```

Keep the shared Xcode project synchronized with `project.yml` when changing targets or build settings. Do not commit user-specific Xcode state, derived build output, or `dist/` artifacts.

## Scope a contribution

Prefer a small change with a testable user outcome. For a behavior change, describe:

- the problem in user terms;
- the observable behavior before and after;
- privacy, permission, accessibility, battery, and localization effects;
- expected behavior after sleep/wake, midnight, timezone changes, and DST where relevant;
- whether app and widget state must remain compatible;
- how the change is verified.

Roadmap text is not implementation status. Update [docs/FEATURES.md](docs/FEATURES.md) only when the acceptance criteria and source agree.

## Privacy gate

The following changes require an explicit design review before implementation:

- any networking API or entitlement;
- cloud synchronization or an account system;
- analytics, telemetry, advertising, remote configuration, crash upload, or automatic in-app updating;
- a third-party runtime dependency;
- broader file access or a new protected-resource permission;
- app, browser, window, screen, keyboard, pointer, or idle-activity observation;
- data retention beyond the documented local fields;
- diagnostic export or logging that could contain user content.

Do not hide such a change behind a feature flag. A disabled feature can still expand the compiled attack surface or signed entitlement boundary.

If an approved change modifies the privacy boundary, update in the same pull request:

- `PRIVACY.md`;
- `SECURITY.md`;
- `Resources/PrivacyInfo.xcprivacy` when applicable;
- the relevant `.entitlements` files;
- `scripts/audit-privacy.sh`;
- automated tests and user-facing permission text.

## Clean-room gate

Contributors must not decompile, disassemble, inspect private resources from, or copy source/assets/copy from the original 1440 application. Publicly observable ideas may be documented as requirements, then independently designed and implemented.

Do not submit:

- copied icons, screenshots, animation timing, sound files, text, layout measurements, or other trade dress;
- code derived from an unavailable or incompatible source license;
- names, identifiers, or assets that imply affiliation;
- implementation details obtained by reverse engineering the original binary.

Record external inspiration and licenses. See [docs/CLEAN_ROOM.md](docs/CLEAN_ROOM.md).

## Code and test expectations

- Use Swift 6 and the concurrency model configured by the project.
- Keep deterministic date calculations in the core package with an injected `Date`, `Calendar`, and `TimeZone` where applicable.
- Recompute countdowns from absolute dates; do not infer elapsed wall time from timer ticks.
- Keep the app target lightweight and use Apple system frameworks.
- Avoid global event taps, private frameworks, method swizzling, dynamic code loading, and shelling out from the app.
- Treat imported files as untrusted and keep parsing bounded.
- Never log task titles, intentions, calendar text, or shared-defaults payloads.
- Give interactive controls clear accessibility labels and keyboard paths.
- Do not encode state or urgency through color alone.
- Respect Reduce Motion and increased-contrast settings.
- Add tests for bug fixes and product logic.

At minimum, relevant changes should cover:

- exact minute-boundary rounding;
- midnight and custom-cutoff transitions;
- spring-forward and fall-back dates;
- timezone and manual clock changes;
- sleep/wake recomputation;
- cross-midnight schedule rules;
- missing/corrupt local values;
- denied/revoked optional authorization;
- widget/app store compatibility;
- malformed and oversized calendar input where applicable.

## Commit and review hygiene

- Preserve unrelated local work.
- Do not commit generated artifacts or credentials.
- Keep formatting-only changes separate from behavior changes when practical.
- Explain verification honestly: deterministic tests, package/signature checks, and static privacy audit are different from physical-device, live permission, runtime network, and interactive visual testing.
- Call out anything not tested.

A review should reject code that weakens the privacy contract merely to make an optional feature easier.

## License

By contributing, you agree that your contribution is licensed under the repository’s [MIT License](LICENSE) and that you have the right to submit it.
