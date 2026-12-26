# 0007. Development tools only in debug builds

- Status: Accepted
- Date: 2026-12-26

## Context

Much of NotchPing was built by reverse-engineering Notification Center: tools that dump its AX tree, log
banner actions and timings, try reply flows, and render UI snapshots and the app icon. They are valuable for
contributors (for example, to see what actions a new app exposes) but they are ~1,500 lines that read
notification content to files and have no place in what users run.

## Decision

Keep them in `Sources/NotchPing/Lab/`, wrapped in `#if DEBUG`, dispatched from `LabCommands.run` before the app
starts (`.build/debug/NotchPing --ax-actions …`). Release builds, which `scripts/bundle.sh` produces, contain
none of it. The icon generator therefore runs from a debug build (`scripts/make-icon.sh`).

## Alternatives considered

- **Delete them** — loses the knowledge of how the private structures were found, and the tools to re-check
  them when macOS changes.
- **A separate executable target** — cleaner separation, but the tools use the app's internal types (model,
  views); sharing them would require making those types `public` or `package`.

## Consequences

- Lab code is held to a lower standard (Spanish comments, ad-hoc output) and is excluded from coverage.
- It still has to compile in Swift 6 mode, since `swift build` and CI build debug.
