# Contributing

Thanks for helping! Bug reports, translations and support for more apps are the most useful contributions.

## Principles

These are not negotiable. A change that breaks one needs an ADR ([docs/adr](docs/adr/README.md)) explaining why.

1. **Privacy first.** Notification text never goes to logs, diagnostics, crash reports or the network.
   NotchPing makes no outgoing connections. Data on disk is opt-out, minimal and mode `0600`.
2. **Interactive stays native.** Calls, permission prompts and verification codes always keep their macOS
   banner, so they work exactly as without NotchPing.
3. **Degrade, never break.** Without a permission, or if macOS changes a private structure, NotchPing keeps
   working with what it has and says what is missing. It never crashes on unexpected AX or database data.
4. **Leave the system as we found it.** On quit the banner window is back in place and no banner stays held.
   NotchPing never changes system settings or the user's notification preferences.
5. **Idle budget.** Under 1% of one core and no work at all when nothing happens. Every timer has tolerance and
   slows down when idle; prefer events (AX observers) over polling.
6. **Pure logic lives in `NotchPingCore`, with tests.** Anything that does not need AppKit or Accessibility
   goes there.
7. **Zero warnings.** Swift 6 language mode, strict concurrency, `swift format lint --strict` clean.
8. **Hard-to-reverse decisions get an ADR.**

## Building

Requirements: macOS 14+, Swift 6 (Xcode 16+ or the matching Command Line Tools).

```sh
swift build                 # debug build (includes the Lab tools)
swift test                  # unit tests (NotchPingCore)
./scripts/bundle.sh         # release build → build/NotchPing.app + build/notch
open build/NotchPing.app
```

`swift run NotchPing` also works, but macOS grants permissions to app bundles, so test permission-dependent
features with `build/NotchPing.app`.

## Signing

macOS ties Accessibility and Full Disk Access to the app's code signature. With ad-hoc signing (the default
when no identity is found) every rebuild looks like a new app and the permissions must be granted again.

To avoid that, create a self-signed code signing certificate once:

1. Open **Keychain Access → Certificate Assistant → Create a Certificate…**
2. Name: `NotchPing Local`, Identity Type: Self-Signed Root, Certificate Type: **Code Signing**.

`scripts/bundle.sh` uses it automatically. Local builds are "NotchPing Dev" (`io.github.adrian2518.notchping.dev`),
a separate app from the released one, so both can be installed at the same time (ADR 0009). To use another identity: `NOTCHPING_SIGN_IDENTITY="…" ./scripts/bundle.sh`.

## Pull requests

`main` is protected: every change goes through a pull request, and CI (build, tests, `bundle.sh`, format
lint) must pass before it can be merged. PRs are squash-merged, so the PR title becomes the commit message:
write it as one. Keep PRs focused; behavior changes that rely on macOS internals cite the measurement or ADR
they depend on (see the PR template).

## Releases

1. Update `CHANGELOG.md`.
2. Tag and push: `git tag v0.2.0 && git push origin v0.2.0`.
3. The `Release` workflow tests, builds the app with the version from the tag, packs
   `NotchPing-<version>.dmg` (`scripts/make-dmg.sh`) and the `notch` CLI, and creates a **draft** release.
4. Review the draft on GitHub and publish it.

Releases are signed with the "NotchPing Release" self-signed certificate stored in the secrets
`NOTCHPING_CERT_P12` and `NOTCHPING_CERT_PASSWORD` of the `release` environment, which only `v*` tags can use
(created once with `scripts/create-release-certificate.sh`). Only maintainers can create `v*` tags.
The same certificate on every release keeps users' permissions across updates; a new one makes them grant the
permissions again. Without the secrets the workflow falls back to ad-hoc signing. Notarization (no Gatekeeper
warning) needs an Apple Developer ID and is not set up.

## Project layout

```
Sources/
  NotchPingCore/        pure logic, no AppKit, unit-tested: payload, modes and rules, banner parsing and
                        vocabulary, dedupe, banner hold bookkeeping, history, server request checks, token
  NotchPing/
    App/                entry point, AppDelegate, AppCoordinator (wiring), menus, permissions, diagnostics
    Notifications/      the sources: Banner/ (Accessibility), SystemSource (database), LocalServer, CallDetector
    UI/                 notch window, model and SwiftUI views
    Settings/           preferences and the Settings window
    Lab/                development tools, compiled only in debug builds
  notch/                the CLI
Tests/NotchPingCoreTests/
Resources/              AppIcon.icns, Localizable.xcstrings
scripts/                bundle.sh, make-dmg.sh, make-icon.sh, release certificate scripts
```

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for how the pieces fit, and [docs/adr](docs/adr/README.md)
for why things are done the way they are. Changing one of those decisions? Write a new ADR in the PR.

## Common contributions

### Support another language for banner buttons

Notification Center names banner buttons in the system language, and NotchPing classifies them by keyword.
Add the words for your language to `Sources/NotchPingCore/BannerVocabulary.swift` (reply, send, close,
interactive…) and a test in `Tests/NotchPingCoreTests/BannerTests.swift`.

### Make quick reply work with another app

Apps expose their "send" control differently (WhatsApp adds a Send action, Telegram reuses Reply). Each way is
a `ReplySendStrategy` in `Sources/NotchPing/Notifications/Banner/ReplySender.swift`; add one if none fits.
The debug build's `--ax-actions` tool dumps a banner's actions and structure to find out what an app offers:

```sh
swift build && .build/debug/NotchPing --ax-actions /tmp/actions.txt 60 hidden
```

(Quit the normal app first: it closes banners as they appear.)

### Translate the app

UI strings are in `Resources/Localizable.xcstrings` (English keys). Open it in Xcode, or edit the JSON, and
add your language. Add it to `CFBundleLocalizations` in `scripts/bundle.sh`.

## Screenshots

The README images are rendered with made-up content (never real notifications):
`swift build && .build/debug/NotchPing --readme-shots "$PWD/docs/images"`.

## Diagnostics

- `notch --status` prints what the sources are doing: detection timings, held banners, recent decisions
  (never notification text).
- Logs go to the unified log: `log stream --predicate 'subsystem BEGINSWITH "io.github.adrian2518.notchping"' --level debug`.

## Style

- Swift 6 language mode with strict concurrency; no warnings.
- Format with `swift format --in-place --recursive Sources Tests` (configuration in `.swift-format`).
- Keep logic that does not need AppKit in `NotchPingCore`, with tests.
- Never log or expose notification text.
