# 0001. Read native banners via Accessibility, with the database as a fallback

- Status: Accepted
- Date: 2026-12-26

## Context

macOS has no public API to observe other apps' notifications. Two private sources exist:

- the Notification Center database (`~/Library/Group Containers/group.com.apple.usernoted/db2/db`), readable
  with Full Disk Access. It has the bundle id of every notification, including those delivered without a
  banner (style "None", Focus), but the record is written about **5 s after delivery**, and it has no buttons;
- the banner itself, an element in the `com.apple.notificationcenterui` process, readable with Accessibility.
  It is available as soon as it appears (~0.3 s) and exposes the banner's buttons as custom actions, but only
  while it is on screen, and only carries the app's display name.

A notification that shows up 5 s late defeats the purpose of the notch.

## Decision

Use both. `BannerSource` reads banners via Accessibility for speed and buttons; `SystemNotificationSource`
polls the database (every 2.5 s, only when the file changed) for completeness. `DedupeTracker` merges the two
copies by normalized text (`cleanedInvisibles`): the database copy only fills in the bundle id and icon.

## Alternatives considered

- **Database only** — simple and needs one permission, but 5 s late and no buttons.
- **Accessibility only** — misses notifications delivered without a banner and gives no bundle id.
- **A Notification Service / private frameworks (`UserNotificationsCore`, XPC to `usernoted`)** — not
  available to third-party apps without disabling SIP; not acceptable for an app others install.

## Consequences

- Two permissions to explain (README, SECURITY.md); the app degrades gracefully with either one missing.
- Dedupe must handle texts that differ in invisible characters (WhatsApp adds U+200E to the banner only).
- Both sources depend on undocumented structures (AX subroles, database schema) that may change in any macOS
  release. They are isolated in `Notifications/` so a breakage stays local.
