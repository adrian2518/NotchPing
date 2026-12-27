# Architecture

The reasons behind the main decisions are in [Architecture Decision Records](adr/README.md).

```
            ┌──────────────────┐   ┌──────────────────────────┐   ┌──────────────┐
            │   BannerSource   │   │ SystemNotificationSource │   │ LocalServer  │
            │  (Accessibility) │   │  (Notification Center DB)│   │ (HTTP, CLI)  │
            └────────┬─────────┘   └────────────┬─────────────┘   └──────┬───────┘
                     │  AsyncStream<SourceEvent>│                        │
                     └──────────────┬───────────┴────────────────────────┘
                                    ▼
                           ┌─────────────────┐  DedupeTracker: banner + DB copies → one item
                           │ AppCoordinator  │  pins banners in use
                           └────────┬────────┘
                                    ▼
                           ┌─────────────────┐  rules, modes, items, reply state
                           │   NotchModel    │──── NativeActionPerforming ───▶ BannerSource
                           └────────┬────────┘     (press buttons, reply, release)
                                    ▼
                         NotchWindowController + SwiftUI views
```

## Sources

Every source conforms to `NotificationSource` and publishes `SourceEvent`s (`.notification`, `.leftNative`,
`.bannerGone`, `.status`) on an `AsyncStream`. `AppCoordinator` consumes them on the main actor.

### BannerSource (Accessibility)

Notification Center (`com.apple.notificationcenterui`) shows banners in a window with subrole
`AXSystemDialog`; each banner is an element with subrole `AXNotificationCenterBanner` whose children
`title` / `subtitle` / `body` hold the text, and whose buttons are custom actions named in the system language.

- **Detection**: an `AXObserver` reports new Notification Center windows; a fallback poll runs every 1.5 s when
  idle and every 100 ms for 10 s after any activity or while banners are held.
- **Hiding**: the banner window is moved off-screen *before* reading (macOS slides banners in for ~0.4 s and
  only accepts Close afterwards), then the banner is closed. The window comes back 1.5 s after the last banner.
- **Holding**: banners with buttons are kept alive off-screen so the notch can press them. An expanded banner
  blocks new banners in macOS, so they are held for at most 20 s unless pinned (the user is hovering the
  expanded notch or typing a reply). `HoldTracker` (Core) does the bookkeeping.
- **Replying**: press Reply, wait for the text area, set its value, then press "send". How to send differs per
  app; `ReplySender` tries a chain of `ReplySendStrategy`s.
- Banners with call, permission or verification buttons (`BannerVocabulary.interactive`) are left to macOS.

### SystemNotificationSource (database)

Reads `~/Library/Group Containers/group.com.apple.usernoted/db2/db` read-only every 2.5 s, only when the file's
modification date or size changed. Records are matched by uuid. macOS writes them ~5 s after delivery.

### LocalServer

`POST /notify` from scripts and the `notch` CLI. Loopback only, bearer token, no browser requests
(see `RequestGuard` and SECURITY.md).

## Merging

A notification shown from its banner is remembered by `DedupeTracker`; when the database record with the same
text arrives it only fills in the bundle id and icon. A database record from the same conversation as a held
banner shares that banner, so replying from either writes to the same chat.

## Concurrency

Swift 6 strict concurrency. UI, model and coordinator are `@MainActor`. `BannerSource` scans on its own serial
queue (AX calls are blocking) and keeps its state in an `OSAllocatedUnfairLock`; the AX observer runs on a
dedicated thread with its own run loop.

## Performance

Idle cost is dominated by timers, so every timer has tolerance and slows down when nothing happens: banner
fallback poll 1.5 s, database 2.5 s (skipped when the file did not change), mouse hover 5 Hz far from the notch
and 30 Hz near it, call detector 2 s, screen share detector 1 s (one WindowServer query, no capture).
