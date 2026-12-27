# 0011. Detect screen sharing with the same signals as Notification Center

- Status: Accepted
- Date: 2026-12-26

## Context

The call mode was meant to keep notification text off other people's screens, but a call is a poor proxy for
that: during a call without sharing nobody sees the notch, and a screen can be shared or recorded with no
microphone in use. macOS itself hides its banners while the display is shared or mirrored (System Settings →
Notifications → "Allow notifications when mirroring or sharing the display", off by default), while NotchPing
kept showing them in the notch.

Inspecting the binaries on macOS 27.3.1:

- `NotificationCenter.app` has a `DisplaySharingStateObserver` that logs `Display sharing state changed to: %d`
  and `display shared %d, screen mirrored state %d`; it imports `CGSIsScreenWatcherPresent`,
  `CGDisplayIsInMirrorSet` and `CGSRegisterNotifyProc`;
- `usernoted` posts `com.apple.notificationcenter.mutenotificationswhilesharingdisplaynotification`;
- the preference behind the setting is `dndMirrored` (`NotificationPreferences.DNDPrefs`).

`SLSIsScreenWatcherPresent()` (the SkyLight name of the same call) returns `false` when nothing captures the
screen. Measured on macOS 27.3.1, it turns `true`, and NotchPing switches to Private and back, while:

- QuickTime Player records the screen;
- the screen is shared in a Microsoft Teams call;
- the screen is shared in Google Meet, from the browser.

Sharing a single window or browser tab was not recorded separately: if it also sets the flag, NotchPing mutes
when the notch is not actually visible, which errs on the private side.

## Decision

`ScreenShareDetector` polls `SLSIsScreenWatcherPresent()` (resolved with `dlsym`, falling back to the `CGS` name)
and `CGDisplayIsInMirrorSet` on every active display once a second. While either is set, the sharing mode applies
(Private by default) on top of the manual and call modes, the most restrictive winning. Becoming visible to
others also collapses a popup on screen and re-hides revealed rows. The end of a share is confirmed after 3 s,
because switching what is shared restarts the capture.

Sharing detection is on by default; call detection becomes opt-in (off by default), since a call alone does not
expose the notch.

## Alternatives considered

- **Keep using the call detector** — misses sharing without a call, and mutes calls nobody else can see.
- **List known meeting apps** — Meet runs in any browser, and recording with QuickTime or OBS exposes the same
  content; the WindowServer flag covers them all.
- **Exclude the notch window from capture (`sharingType = .none`)** — would also hide NotchPing from the user's
  own screenshots, and whether ScreenCaptureKit honours it is unmeasured.
- **Listen to the Darwin notification instead of polling** — it is posted by `usernoted`, so it may only fire
  when the user's setting mutes notifications; not measured yet.

## Consequences

- One private, symbol-resolved call: if a macOS release removes it, only mirroring is detected and the app logs
  it at launch.
- Any capture counts, including tools that only look at the screen (some screenshot or remote-desktop tools).
- The user's macOS setting (`dndMirrored`) is not read yet: NotchPing applies its own sharing mode.
