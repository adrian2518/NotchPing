# AGENTS.md

Guidance for AI coding agents (and humans in a hurry) working on NotchPing, a macOS app that shows system
notifications in the MacBook notch.

## Rules

Follow the **Principles** in [CONTRIBUTING.md](CONTRIBUTING.md#principles). The ones agents break most often:

- Never log, print, persist or return notification text (titles, bodies). Diagnostics may contain ids, counts,
  timings and button names only. This includes debug output, test fixtures copied from real data and commit messages.
- Never add network calls. The only network code is the loopback server in `Notifications/LocalServer.swift`.
- Do not weaken `RequestGuard` (token, `Origin`, `Host` checks) or the `0600` file modes.
- Banners with interactive actions (`BannerVocabulary.interactive`) must stay native.
- Read [docs/adr](docs/adr/README.md) before changing banner detection, hiding, holding or replying: most
  "obvious simplifications" there were tried and measured to fail.

## Commands

```sh
swift build                                   # debug build, includes Lab tools; must have zero warnings
swift test                                    # NotchPingCore unit tests (Swift Testing)
swift format lint --strict --recursive Sources Tests
swift format --in-place --recursive Sources Tests
./scripts/bundle.sh                           # release .app in build/ (needed to test permissions)
build/notch --status                          # diagnostics of the running app
```

## Where things are

- `Sources/NotchPingCore/` — pure logic, no AppKit. Put new logic here when possible, with tests in
  `Tests/NotchPingCoreTests/`.
- `Sources/NotchPing/Notifications/` — sources (`BannerSource` via Accessibility, `SystemSource` via the
  Notification Center database, `LocalServer`). They conform to `NotificationSource` and emit `SourceEvent`s.
- `Sources/NotchPing/Notifications/Banner/ReplySender.swift` — per-app reply strategies (ADR 0004).
- `Sources/NotchPing/App/AppCoordinator.swift` — wiring and dedupe between sources.
- `Sources/NotchPing/UI/` — notch window, `NotchModel`, SwiftUI views. `Settings/` — preferences and window.
- `Sources/NotchPing/Lab/` — debug-only reverse-engineering tools (ADR 0007).
- `docs/ARCHITECTURE.md`, `docs/adr/` — design and decisions.

## Conventions

- Swift 6, strict concurrency. UI, model and coordinator are `@MainActor`; `BannerSource` uses a serial queue
  plus an `OSAllocatedUnfairLock` for its state. Do not block the main actor with AX calls.
- User-facing strings: English keys via `String(localized:)` / SwiftUI literals; add the Spanish translation to
  `Resources/Localizable.xcstrings`.
- Comments and docs in English; explain *why*, not what.
- Behavior that depends on macOS internals must cite the measurement or ADR it relies on.

## Testing changes that touch banners

Unit tests cannot cover Accessibility. After `./scripts/bundle.sh`, run `build/NotchPing.app` (it needs the
Accessibility and Full Disk Access permissions) and trigger real notifications. Quit it with
`osascript -e 'quit app "NotchPing"'` (not `kill`, which can leave the banner window off-screen). Lab tools need
the normal app to be closed first. Do not send messages on the user's behalf without explicit consent.
