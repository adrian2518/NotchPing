# 0010. Open the native reply field only when the user presses Reply

- Status: Accepted
- Date: 2026-12-26
- Amends: [0003](0003-hold-banners-with-buttons-for-20-seconds.md)

## Context

Up to 0.1.1, NotchPing pressed the banner's Reply action as soon as a reply-capable banner arrived, because an
expanded banner does not expire (ADR 0003). Measured on macOS 27.3.1:

- the opened text area takes the **keyboard** from the app the user is typing in: the frontmost app does not
  change, but Accessibility reports Notification Center as the focused application, and the keys go to the
  hidden field (they could be sent to the chat by pressing Return);
- giving the keyboard back does not work: `AXFrontmost`, `AXMain`, `AXRaise` on the previous app and
  `NSRunningApplication.activate()` all return success while Notification Center keeps the focus; making the
  non-activating notch panel key and then ordering it out does not take it either;
- without the field, a held banner off-screen is closed by macOS **5.5 s** after it appears.

## Decision

Do not open the field on arrival. When the user presses Reply in the notch, open it (`prepareReply`), then
activate NotchPing and make the notch panel key so the typing goes to the notch; when the reply ends, activate
the app that was active before.

## Alternatives considered

- **Open on arrival and give the focus back** — see the measurements above.
- **Open only when the keyboard is idle** — the next keystroke still lands in the hidden field.

## Consequences

- Quick reply is offered for about 5 s after a notification arrives; once Reply is pressed, the banner stays
  alive while the user types (it is pinned).
- Typing elsewhere is never interrupted by an incoming notification.
- If macOS keeps unexpanded banners alive longer in a future release, the window grows by itself.
