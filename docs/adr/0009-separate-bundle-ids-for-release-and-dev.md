# 0009. Separate bundle identifiers for releases and development builds

- Status: Accepted
- Date: 2026-12-26

## Context

Until 0.1.0 every build used `local.notchping.app`. Releases are signed with "NotchPing Release" (ADR 0008) and
local builds with each developer's own identity, so two apps with the **same identifier and different
signatures** could exist on one Mac. macOS keys several things by identifier and checks the signature:

- Login items (`SMAppService`): an item registered by one copy cannot be taken over by the other; `register()`
  fails with `EPERM` ("Operation not permitted"). This happened installing 0.1.0 over a local build.
- Privacy permissions (TCC): switching copies asks for Accessibility and Full Disk Access again.
- Launch Services / Spotlight: "open NotchPing" may start either copy.

`local.*` was also never a real reverse-DNS name for a public project.

## Decision

- Releases: `io.github.adrian2518.notchping`, set by the release workflow.
- Local builds (`scripts/bundle.sh` default): `io.github.adrian2518.notchping.dev`, shown as "NotchPing Dev".
- On first launch, preferences are copied from `local.notchping.app` if the new identifier has none
  (`PreferencesMigration`, tested). Permissions cannot be migrated: they are granted once more.
- `AppIdentity` (Core) holds the identifiers; NotchPing ignores its own notifications and microphone use for all
  of them.

## Alternatives considered

- **One identifier, same certificate everywhere** — would require sharing the release key with every developer.
- **Keep `local.notchping.app` for releases** — keeps the clash with local builds.

## Consequences

- A release and a dev build can be installed and given permissions side by side (not run at the same time: they
  share the local server port and the files in Application Support).
- The login item left by an old `local.notchping.app` build must be turned off from that build or in
  System Settings → General → Login Items. The app now explains this instead of showing "Operation not permitted".
