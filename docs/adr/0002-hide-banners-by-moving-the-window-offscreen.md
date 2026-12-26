# 0002. Hide native banners by moving their window off-screen

- Status: Accepted
- Date: 2026-12-26

## Context

If NotchPing shows a notification and the macOS banner also shows, the user sees everything twice. The banner
cannot be suppressed before it appears. Closing it right away (its "Close" custom action) is not enough:
macOS slides the banner in for ~0.4 s and ignores Close until the animation ends, so it is always visible for
a moment. Setting the user's notification style to "None" would also remove the database's timely signal and
is a system setting we should not change.

## Decision

As soon as a banner window (`AXSystemDialog` with banners) is detected, move it to (30000, -30000) by setting
its `AXPosition`, *before* reading anything; then read the banner and close it (or hold it, see ADR 0003).
Restore the window 1.5 s after the last banner was seen, which covers the exit animation. Windows with
interactive banners (calls, permission prompts, verifications) are never moved.

## Alternatives considered

- **Close the banner immediately** — still visible during the slide-in animation.
- **Ask users to set banner style to None** — loses the banner as a fast source (ADR 0001) and its buttons.
- **Cover the banner with our own window** — fragile with Spaces and full-screen apps, and it would block clicks.

## Consequences

- The window must always be put back: on quit (`BannerSource.stop()`), and when a banner must stay native.
  Quitting with `kill -9` can leave it off-screen until Notification Center restarts.
- Detection speed matters: an `AXObserver` reports new windows immediately and a fallback poll catches the rest.
- Banners still exist off-screen, which is what makes their buttons usable (ADR 0003).
