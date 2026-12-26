# Changelog

## 0.1.2 — 2026-12-26

- An incoming notification no longer takes the keyboard from the app you are typing in. Quick reply is now
  offered for about 5 seconds after a notification arrives (ADR 0010).
- The notch closes when the pointer leaves it with an empty reply field.
- Repository: protected `main` (pull requests with passing CI), release signing secrets in a `release`
  environment limited to `v*` tags, pinned GitHub Actions with Dependabot, code of conduct and issue templates.

## 0.1.1 — 2026-12-26

- New bundle identifier `io.github.adrian2518.notchping`; local builds are "NotchPing Dev" with their own
  identifier, so both can be installed side by side. Preferences from 0.1.0 are migrated on first launch;
  Accessibility and Full Disk Access must be granted again once.
- "Open at login" explains what to do when another copy of NotchPing already owns the login item, instead of
  "Operation not permitted".

## 0.1.0 — 2026-12-26

First public version.

- Notifications in the notch: popup, list on hover, unread counter and app icons.
- Native banners read via Accessibility and hidden; Notification Center database as a fallback.
- Native buttons and quick reply (WhatsApp, Telegram and apps with a Send action).
- Modes (Normal, No popup, Private, Paused), call detection and per-app rules.
- Local HTTP API and `notch` CLI, protected by a token.
- Optional on-disk history (50 items, 3 days, mode 0600).
- English and Spanish.
- Signed DMG on GitHub Releases.
