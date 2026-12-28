# Changelog

## 0.2.1 — 2026-12-27

First public release since 0.1.2: it also brings everything listed under 0.2.0, which was never published.

- Opening or answering a notification from WhatsApp, Telegram, Messages or Signal now clears every
  notification from the same chat. A private chat and a group stay apart.

## 0.2.0 — 2026-12-26

- Screen sharing aware: while the screen is shared, recorded or mirrored (Teams, Meet, Zoom, QuickTime…),
  notifications switch to the sharing mode (Private by default), at the same moment macOS hides its own banners.
  A popup on screen closes and revealed rows are hidden again (ADR 0011).
- Call detection is now optional and **off by default**, also for existing installs that never changed it: a call
  alone does not expose the notch. Turn it back on in Settings → Auto mute.
- Settings regrouped: General, Notifications (mode, notch icons, native banners, buttons), Auto mute (screen
  sharing and calls), Apps, Permissions and About, which now shows the version.
- Menu bar menu simplified: the modes are listed directly, with a line explaining when auto mute overrides them.
  "Send test notification", "Clear all" and "I'm in a call" moved to Settings.
- CI: a new push to a pull request cancels its older run; jobs are capped at 20 minutes.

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
