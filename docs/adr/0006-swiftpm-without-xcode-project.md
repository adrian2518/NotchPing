# 0006. Build with SwiftPM only, no Xcode project

- Status: Accepted
- Date: 2026-12-26

## Context

The app is small (two executables and a library) and should be buildable by contributors from the command line
and in CI. Xcode projects produce large, merge-conflict-prone files. SwiftPM builds executables but not `.app`
bundles, and resources in executable targets go to a `NotchPing_NotchPing.bundle` that `Bundle.module` looks
for at the root of the `.app`, which breaks code signing.

## Decision

Use `Package.swift` only (Swift 6 language mode). `scripts/bundle.sh` assembles the `.app`: copies the release
binary and `Resources/AppIcon.icns`, compiles `Resources/Localizable.xcstrings` into `<lang>.lproj` with
`xcstringstool`, writes the `Info.plist`, and signs. Localized strings therefore resolve from `Bundle.main`;
`swift run` shows the English keys.

## Alternatives considered

- **Xcode project or workspace** — standard for apps, but noisy diffs and harder CI; can be generated later if
  needed (e.g. for notarization with an archive).
- **SwiftPM resources (`.process`)** — the generated bundle lands where code signing rejects it.
- **Tuist / XcodeGen** — extra tooling for little gain at this size.

## Consequences

- Anything Xcode would do for an app bundle (Info.plist, entitlements, signing) is in `bundle.sh` and must be
  kept there.
- Opening `Package.swift` in Xcode works for editing and debugging.
