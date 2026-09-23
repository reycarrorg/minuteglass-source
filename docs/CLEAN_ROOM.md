# Clean-Room Development Policy

MinuteGlass is an independent implementation inspired by a simple publicly described idea: displaying the minutes remaining in the day in the macOS menu bar.

This policy protects the project from accidentally incorporating proprietary code, assets, text, or trade dress.

## What clean-room means here

Requirements may be based on:

- behavior visible during ordinary use of lawfully obtained software;
- public product pages, public privacy policies, public help text, and public reviews;
- Apple’s public documentation and human-interface guidance;
- original user research and independently designed enhancements;
- compatible open-source projects whose license and attribution requirements are recorded and followed.

Implementation must be written independently from those behavioral requirements using public APIs and original design work.

## Prohibited inputs

Do not use or submit:

- decompiled, disassembled, debugged, instrumented, or class-dumped output from the original 1440 application;
- extracted application resources, icons, sounds, strings, nibs, storyboards, metadata, or private configuration;
- leaked or non-public source code, design files, documentation, or developer communications;
- copied screenshots used as pixel-measurement templates;
- copied brand names, logo shapes, taglines, marketing copy, distinctive layout, animation choreography, or other trade dress;
- code copied from a repository without a compatible license and the required notices;
- undocumented/private Apple APIs discovered by inspecting another app.

Do not ask a contributor who has inspected prohibited material to translate those implementation details into “requirements.” That does not restore separation.

## Allowed behavior record

The baseline public observation is intentionally narrow:

- the referenced product publicly describes itself as a macOS menu-bar app that shows how many minutes remain until midnight;
- its public privacy page states that it does not collect/store personal information and does not send or receive internet data;
- the public site lists macOS 10.12+.

MinuteGlass independently chooses its own name, icon, wording, information hierarchy, settings, colors, typography, accessibility behavior, source architecture, and extensions.

## Independent enhancements

The following MinuteGlass ideas are original product requirements or common utility patterns rather than attempts to reproduce hidden 1440 implementation details:

- custom/weekday cutoffs and explicit overtime behavior;
- focus and next-anchor lenses;
- reserved-time budgeting;
- user-selected calendar-file import;
- widgets, profiles, privacy presentation, automation, and accessibility;
- local diagnostics and verifiable privacy/release tooling.

Each enhancement must still respect third-party licenses and avoid another product’s distinctive trade dress.

## Naming and visual identity

Do not ship under “1440,” imitate the original icon, or describe MinuteGlass as official, endorsed, or affiliated. “MinuteGlass” is a working project identity and still requires normal trademark, domain, and App Store clearance before public distribution.

Use original:

- app icon and symbol composition;
- colors and gradients;
- typography and spacing;
- copy and accessibility descriptions;
- screenshots and promotional material;
- sound and motion design.

Apple system symbols and standard controls must be used according to Apple’s terms and platform guidance.

## Source provenance record

When an external source materially informs a feature or implementation, record it in the change description or a dedicated notice with:

| Field | Required detail |
| --- | --- |
| Source | Public URL, package/repository, book, or Apple documentation |
| Access date | Date the source was reviewed |
| Material used | Behavioral fact, public API guidance, algorithm, code, or asset |
| License | Applicable license and version |
| Project use | How MinuteGlass independently uses or adapts the material |
| Attribution | Required notice and where it appears |

Public product pages should support behavioral requirements only, not visual copying.

## Contributor attestation

By submitting a contribution, the contributor represents that:

1. they have the right to submit it under the MIT License;
2. it was not derived from prohibited material described above;
3. copied or adapted open-source material is compatible, identified, and attributed;
4. it uses public Apple APIs;
5. it does not intentionally create brand confusion with 1440 or another product.

If a contributor is unsure whether prior exposure creates a conflict, disclose that privately before contributing to the affected area. The maintainers can reassign or independently re-specify the work.

## Review checklist

- Is the change described by an independently written behavior/acceptance criterion?
- Does it introduce copied text, assets, measurements, or a suspiciously exact visual match?
- Are all external code/assets licensed and attributed?
- Does it use only public Apple APIs?
- Does it preserve the MinuteGlass brand and privacy model?
- Can a reviewer explain the implementation entirely from this repository and public documentation?

If any answer is uncertain, pause the contribution until provenance is resolved.
