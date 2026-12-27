# Architecture Decision Records

Short records of decisions that are not obvious from the code, with the alternatives that were rejected and why.
Most of them come from measuring how macOS Notification Center behaves.

| # | Decision | Status |
|---|---|---|
| [0001](0001-read-banners-via-accessibility.md) | Read native banners via Accessibility, with the database as a fallback | Accepted |
| [0002](0002-hide-banners-by-moving-the-window-offscreen.md) | Hide native banners by moving their window off-screen | Accepted |
| [0003](0003-hold-banners-with-buttons-for-20-seconds.md) | Keep banners with buttons alive for at most 20 s | Accepted |
| [0004](0004-per-app-reply-strategies.md) | Send replies through a chain of per-app strategies | Accepted |
| [0005](0005-local-http-server-with-token.md) | Local HTTP server on loopback, with a bearer token | Accepted |
| [0006](0006-swiftpm-without-xcode-project.md) | Build with SwiftPM only, no Xcode project | Accepted |
| [0007](0007-lab-tools-only-in-debug-builds.md) | Development tools only in debug builds | Accepted |
| [0008](0008-self-signed-release-certificate.md) | Sign releases with a self-signed certificate kept in CI secrets | Accepted |
| [0009](0009-separate-bundle-ids-for-release-and-dev.md) | Separate bundle identifiers for releases and development builds | Accepted |
| [0010](0010-open-the-reply-field-only-on-demand.md) | Open the native reply field only when the user presses Reply | Accepted |
| [0011](0011-detect-screen-sharing-like-notification-center.md) | Detect screen sharing with the same signals as Notification Center | Accepted |

## Writing a new ADR

Add one when a decision is hard to reverse or someone will reasonably ask "why not X?". Copy
[template.md](template.md), number it, keep it under a page, and add it to the table. Do not edit an accepted
ADR to change the decision: write a new one that supersedes it and mark the old one as "Superseded by NNNN".
