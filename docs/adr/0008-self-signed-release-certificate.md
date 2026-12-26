# 0008. Sign releases with a self-signed certificate kept in CI secrets

- Status: Accepted
- Date: 2026-12-26

## Context

NotchPing is distributed as a DMG on GitHub Releases. macOS ties the Accessibility and Full Disk Access
permissions to the app's *designated requirement*, which for a signed app includes its signing certificate.

- Ad-hoc signed apps have a requirement based on their code hash, so **every update loses both permissions**.
- Notarization removes the Gatekeeper warning on first launch, but needs an Apple Developer ID (paid).

## Decision

Sign every release with the same self-signed code signing certificate, "NotchPing Release", created once by
`scripts/create-release-certificate.sh`. Its `.p12` and password are GitHub Actions secrets; the release workflow
imports them into a temporary keychain (`scripts/ci-import-certificate.sh`), signs the app, the DMG and the CLI,
and deletes the keychain. The designated requirement becomes `identifier "local.notchping.app" and certificate
leaf = H"…"`, stable across releases.

## Alternatives considered

- **Ad-hoc signing** — free, but users must grant two permissions again after every update.
- **Apple Developer ID + notarization** — best experience, but a yearly cost. The workflow can add it later by
  swapping the secrets and adding a `notarytool` step.

## Consequences

- Users still confirm the first launch in System Settings → Privacy & Security ("Open Anyway").
- The certificate must not be lost or replaced: a new one means a new identity and permissions granted again.
  The maintainer keeps a backup outside the repository.
- Local builds use a different identity ("NotchPing Local", see CONTRIBUTING.md), so switching between a local
  build and a release asks for the permissions once.
